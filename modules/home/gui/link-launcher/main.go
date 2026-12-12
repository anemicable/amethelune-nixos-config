package main

import (
	"bufio"
	"bytes"
	"encoding/hex"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

type BrowserProfile struct {
	ID             string
	Label          string
	AppIDs         []string
	BookmarkPaths  []string
	LaunchCmd      []string
	IsDefaultOrder int
}

type BookmarkItem struct {
	Title    string
	URL      string
	Folder   string
	Priority int // 0 = bookmark bar root, 1 = bookmark bar subfolder, 2 = other/synced
	Order    int
}

type ActiveBrowser struct {
	Profile  BrowserProfile
	WindowID uint64
	Backend  string // "niri" or "hyprland"
}

// --- Niri IPC structures ---

type niriWorkspace struct {
	ID        uint64 `json:"id"`
	IsFocused bool   `json:"is_focused"`
}

type niriWindow struct {
	ID          uint64  `json:"id"`
	AppID       *string `json:"app_id"`
	WorkspaceID *uint64 `json:"workspace_id"`
	IsFocused   bool    `json:"is_focused"`
}

type niriWorkspacesReply struct {
	Ok *struct {
		Workspaces []niriWorkspace `json:"Workspaces"`
	} `json:"Ok"`
}

type niriWindowsReply struct {
	Ok *struct {
		Windows []niriWindow `json:"Windows"`
	} `json:"Ok"`
}

// --- Hyprland IPC structures ---

type hyprWorkspace struct {
	ID int `json:"id"`
}

type hyprClient struct {
	Address   string `json:"address"`
	Class     string `json:"class"`
	Workspace struct {
		ID int `json:"id"`
	} `json:"workspace"`
	FocusHistoryID int `json:"focusHistoryID"`
}

// --- Chromium Bookmarks JSON structures ---

type chromiumBookmarksFile struct {
	Roots map[string]chromiumBookmarkNode `json:"roots"`
}

// --- DMS dynamic color cache (~/.cache/DankMaterialShell/dms-colors.json) ---

type dmsColorsFile struct {
	Mode   string                       `json:"mode"`
	Colors map[string]map[string]string `json:"colors"`
}

func hexToFuzzel(hexColor, alpha string) string {
	h := strings.TrimPrefix(strings.TrimSpace(hexColor), "#")
	if len(h) == 6 {
		return strings.ToLower(h + alpha)
	}
	if len(h) == 8 {
		return strings.ToLower(h)
	}
	return ""
}

func loadDMSColorArgs(home string) []string {
	cacheDir := os.Getenv("XDG_CACHE_HOME")
	if cacheDir == "" {
		cacheDir = filepath.Join(home, ".cache")
	}
	path := filepath.Join(cacheDir, "DankMaterialShell", "dms-colors.json")
	data, err := os.ReadFile(path)
	if err != nil {
		return nil
	}

	var parsed dmsColorsFile
	if err := json.Unmarshal(data, &parsed); err != nil {
		return nil
	}

	mode := parsed.Mode
	if mode == "" {
		mode = "dark"
	}
	palette, ok := parsed.Colors[mode]
	if !ok {
		palette, ok = parsed.Colors["dark"]
		if !ok {
			return nil
		}
	}

	var args []string
	addColor := func(flagName, token, alpha string) {
		if raw, exists := palette[token]; exists {
			if c := hexToFuzzel(raw, alpha); c != "" {
				args = append(args, flagName, c)
			}
		}
	}

	addColor("--background-color", "surface_container", "f2")
	addColor("--text-color", "on_surface", "ff")
	addColor("--prompt-color", "primary", "ff")
	addColor("--placeholder-color", "on_surface_variant", "ff")
	addColor("--input-color", "on_surface", "ff")
	addColor("--match-color", "primary", "ff")
	addColor("--selection-color", "primary_container", "ff")
	addColor("--selection-text-color", "on_primary_container", "ff")
	addColor("--selection-match-color", "primary", "ff")
	addColor("--border-color", "outline_variant", "cc")

	return args
}

type chromiumBookmarkNode struct {
	Name     string                 `json:"name"`
	Type     string                 `json:"type"`
	URL      string                 `json:"url"`
	Children []chromiumBookmarkNode `json:"children"`
}

func knownProfiles(home string) []BrowserProfile {
	cfg := filepath.Join(home, ".config")
	return []BrowserProfile{
		{
			ID:     "vivaldi-moonflow",
			Label:  "Vivaldi Moonflow",
			AppIDs: []string{"vivaldi-moonflow"},
			BookmarkPaths: []string{
				filepath.Join(cfg, "vivaldi-moonflow", "Default", "Bookmarks"),
			},
			LaunchCmd:      []string{"vivaldi", "--user-data-dir=" + filepath.Join(cfg, "vivaldi-moonflow"), "--class=vivaldi-moonflow"},
			IsDefaultOrder: 0,
		},
		{
			ID:     "vivaldi-coding",
			Label:  "Vivaldi Coding",
			AppIDs: []string{"vivaldi-coding"},
			BookmarkPaths: []string{
				filepath.Join(cfg, "vivaldi-coding", "Default", "Bookmarks"),
			},
			LaunchCmd:      []string{"vivaldi", "--user-data-dir=" + filepath.Join(cfg, "vivaldi-coding"), "--class=vivaldi-coding"},
			IsDefaultOrder: 1,
		},
		{
			ID:     "vivaldi-shopping",
			Label:  "Vivaldi Shopping",
			AppIDs: []string{"vivaldi-shopping"},
			BookmarkPaths: []string{
				filepath.Join(cfg, "vivaldi-shopping", "Default", "Bookmarks"),
			},
			LaunchCmd:      []string{"vivaldi", "--user-data-dir=" + filepath.Join(cfg, "vivaldi-shopping"), "--class=vivaldi-shopping"},
			IsDefaultOrder: 2,
		},
		{
			ID:     "brave-constellation",
			Label:  "Brave Constellation",
			AppIDs: []string{"brave-constellation"},
			BookmarkPaths: []string{
				filepath.Join(cfg, "brave-constellation", "Default", "Bookmarks"),
			},
			LaunchCmd:      []string{"brave", "--user-data-dir=" + filepath.Join(cfg, "brave-constellation"), "--class=brave-constellation"},
			IsDefaultOrder: 3,
		},
		{
			ID:     "google-chrome",
			Label:  "Chrome Luna",
			AppIDs: []string{"google-chrome", "com.google.Chrome"},
			BookmarkPaths: []string{
				filepath.Join(home, ".var", "app", "com.google.Chrome", "config", "google-chrome", "Luna", "Bookmarks"),
				filepath.Join(cfg, "google-chrome", "Luna", "Bookmarks"),
			},
			LaunchCmd:      []string{"flatpak", "run", "com.google.Chrome", "--profile-directory=Luna"},
			IsDefaultOrder: 4,
		},
		{
			ID:             "firefox",
			Label:          "Firefox",
			AppIDs:         []string{"firefox", "org.mozilla.firefox"},
			BookmarkPaths:  nil,
			LaunchCmd:      []string{"firefox", "--new-tab"},
			IsDefaultOrder: 5,
		},
	}
}

func matchProfile(appID string, profiles []BrowserProfile) (BrowserProfile, bool) {
	lower := strings.ToLower(strings.TrimSpace(appID))
	for _, p := range profiles {
		for _, candidate := range p.AppIDs {
			if lower == strings.ToLower(candidate) {
				return p, true
			}
		}
	}
	return BrowserProfile{}, false
}

// --- Niri IPC helpers ---

func niriRequest(sockPath, payload string) ([]byte, error) {
	conn, err := net.Dial("unix", sockPath)
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	if _, err := conn.Write([]byte(payload + "\n")); err != nil {
		return nil, err
	}
	scanner := bufio.NewScanner(conn)
	scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)
	if !scanner.Scan() {
		if err := scanner.Err(); err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("empty reply from niri")
	}
	return scanner.Bytes(), nil
}

func detectNiriBrowser(profiles []BrowserProfile) *ActiveBrowser {
	sock := os.Getenv("NIRI_SOCKET")
	if sock == "" {
		return nil
	}

	wsRaw, err := niriRequest(sock, `"Workspaces"`)
	if err != nil {
		return nil
	}
	var wsReply niriWorkspacesReply
	if err := json.Unmarshal(wsRaw, &wsReply); err != nil || wsReply.Ok == nil {
		return nil
	}

	var focusedWS uint64
	foundWS := false
	for _, ws := range wsReply.Ok.Workspaces {
		if ws.IsFocused {
			focusedWS = ws.ID
			foundWS = true
			break
		}
	}
	if !foundWS {
		return nil
	}

	winRaw, err := niriRequest(sock, `"Windows"`)
	if err != nil {
		return nil
	}
	var winReply niriWindowsReply
	if err := json.Unmarshal(winRaw, &winReply); err != nil || winReply.Ok == nil {
		return nil
	}

	var fallback *ActiveBrowser
	for _, w := range winReply.Ok.Windows {
		if w.WorkspaceID == nil || *w.WorkspaceID != focusedWS || w.AppID == nil {
			continue
		}
		prof, ok := matchProfile(*w.AppID, profiles)
		if !ok {
			continue
		}
		candidate := &ActiveBrowser{
			Profile:  prof,
			WindowID: w.ID,
			Backend:  "niri",
		}
		if w.IsFocused {
			return candidate
		}
		if fallback == nil {
			fallback = candidate
		}
	}
	return fallback
}

func focusNiriWindow(windowID uint64) {
	sock := os.Getenv("NIRI_SOCKET")
	if sock == "" || windowID == 0 {
		return
	}
	payload := fmt.Sprintf(`{"Action":{"FocusWindow":{"id":%d}}}`, windowID)
	_, _ = niriRequest(sock, payload)
}

// --- Hyprland IPC helpers ---

func hyprRequest(sockPath, cmd string) ([]byte, error) {
	conn, err := net.Dial("unix", sockPath)
	if err != nil {
		return nil, err
	}
	defer conn.Close()

	if _, err := conn.Write([]byte(cmd)); err != nil {
		return nil, err
	}
	var buf bytes.Buffer
	if _, err := buf.ReadFrom(conn); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func detectHyprlandBrowser(profiles []BrowserProfile) *ActiveBrowser {
	sig := os.Getenv("HYPRLAND_INSTANCE_SIGNATURE")
	if sig == "" {
		return nil
	}
	runtimeDir := os.Getenv("XDG_RUNTIME_DIR")
	if runtimeDir == "" {
		return nil
	}
	sock := filepath.Join(runtimeDir, "hypr", sig, ".socket.sock")

	wsRaw, err := hyprRequest(sock, "j/activeworkspace")
	if err != nil {
		return nil
	}
	var activeWS hyprWorkspace
	if err := json.Unmarshal(wsRaw, &activeWS); err != nil {
		return nil
	}

	clientsRaw, err := hyprRequest(sock, "j/clients")
	if err != nil {
		return nil
	}
	var clients []hyprClient
	if err := json.Unmarshal(clientsRaw, &clients); err != nil {
		return nil
	}

	sort.Slice(clients, func(i, j int) bool {
		return clients[i].FocusHistoryID < clients[j].FocusHistoryID
	})
	for _, c := range clients {
		if c.Workspace.ID != activeWS.ID {
			continue
		}
		if prof, ok := matchProfile(c.Class, profiles); ok {
			return &ActiveBrowser{
				Profile: prof,
				Backend: "hyprland",
			}
		}
	}
	return nil
}

// --- Bookmark loading ---

func loadProfileBookmarks(paths []string, orderStart int) []BookmarkItem {
	var data []byte
	var err error
	for _, p := range paths {
		data, err = os.ReadFile(p)
		if err == nil {
			break
		}
	}
	if len(data) == 0 {
		return nil
	}

	var parsed chromiumBookmarksFile
	if err := json.Unmarshal(data, &parsed); err != nil {
		return nil
	}

	var items []BookmarkItem
	order := orderStart

	var walk func(node chromiumBookmarkNode, basePriority int, folder string, depth int)
	walk = func(node chromiumBookmarkNode, basePriority int, folder string, depth int) {
		switch node.Type {
		case "url":
			if node.URL == "" {
				return
			}
			prio := basePriority
			if basePriority == 0 && depth > 1 {
				prio = 1
			}
			title := strings.TrimSpace(node.Name)
			if title == "" {
				title = node.URL
			}
			items = append(items, BookmarkItem{
				Title:    title,
				URL:      node.URL,
				Folder:   folder,
				Priority: prio,
				Order:    order,
			})
			order++
		case "folder":
			nextFolder := folder
			if depth > 0 && node.Name != "" {
				if nextFolder == "" {
					nextFolder = node.Name
				} else {
					nextFolder = nextFolder + "/" + node.Name
				}
			}
			for _, child := range node.Children {
				walk(child, basePriority, nextFolder, depth+1)
			}
		}
	}

	if bar, ok := parsed.Roots["bookmark_bar"]; ok {
		walk(bar, 0, "", 0)
	}
	if other, ok := parsed.Roots["other"]; ok {
		walk(other, 2, "", 0)
	}
	if synced, ok := parsed.Roots["synced"]; ok {
		walk(synced, 2, "", 0)
	}

	return items
}

func dedupeAndSort(items []BookmarkItem) []BookmarkItem {
	sort.SliceStable(items, func(i, j int) bool {
		if items[i].Priority != items[j].Priority {
			return items[i].Priority < items[j].Priority
		}
		return items[i].Order < items[j].Order
	})

	seen := make(map[string]struct{}, len(items))
	out := make([]BookmarkItem, 0, len(items))
	for _, item := range items {
		if _, exists := seen[item.URL]; exists {
			continue
		}
		seen[item.URL] = struct{}{}
		out = append(out, item)
	}
	return out
}

func compactHost(rawURL string) string {
	u, err := url.Parse(rawURL)
	if err != nil || u.Host == "" {
		return rawURL
	}
	host := strings.TrimPrefix(u.Host, "www.")
	return host
}

func faviconCacheDir(home string) string {
	cacheDir := os.Getenv("XDG_CACHE_HOME")
	if cacheDir == "" {
		cacheDir = filepath.Join(home, ".cache")
	}
	return filepath.Join(cacheDir, "amethelune-links", "favicons")
}

func safeHostFilename(host string) string {
	h := strings.ToLower(strings.TrimSpace(host))
	h = strings.ReplaceAll(h, ":", "_")
	h = strings.ReplaceAll(h, "/", "_")
	h = strings.ReplaceAll(h, "\\", "_")
	h = strings.ReplaceAll(h, "..", "_")
	if h == "" || h == "." {
		return ""
	}
	return h + ".png"
}

func faviconPathsForProfiles(profiles []BrowserProfile) []string {
	var out []string
	for _, p := range profiles {
		for _, bp := range p.BookmarkPaths {
			fp := filepath.Join(filepath.Dir(bp), "Favicons")
			if _, err := os.Stat(fp); err == nil {
				out = append(out, fp)
			}
		}
	}
	return out
}

func copyFileToTemp(src string) (string, error) {
	in, err := os.Open(src)
	if err != nil {
		return "", err
	}
	defer in.Close()

	tmp, err := os.CreateTemp("", "amethelune-favicons-*.db")
	if err != nil {
		return "", err
	}
	tmpPath := tmp.Name()
	if _, err := io.Copy(tmp, in); err != nil {
		tmp.Close()
		_ = os.Remove(tmpPath)
		return "", err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return "", err
	}
	return tmpPath, nil
}

func syncFavicons(sqliteBin string, profiles []BrowserProfile, cacheDir string) {
	if sqliteBin == "" {
		return
	}
	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		return
	}

	written := make(map[string]struct{})
	pngMagic := []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}

	const query = `SELECT im.page_url, hex(fb.image_data)
FROM icon_mapping im
JOIN favicon_bitmaps fb ON im.icon_id = fb.icon_id
WHERE fb.image_data IS NOT NULL
ORDER BY fb.width DESC;`

	for _, dbPath := range faviconPathsForProfiles(profiles) {
		tmpPath, err := copyFileToTemp(dbPath)
		if err != nil {
			continue
		}

		cmd := exec.Command(sqliteBin, "-separator", "\t", tmpPath, query)
		out, err := cmd.Output()
		_ = os.Remove(tmpPath)
		if err != nil {
			continue
		}

		scanner := bufio.NewScanner(bytes.NewReader(out))
		scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)
		for scanner.Scan() {
			line := scanner.Text()
			tabIdx := strings.IndexByte(line, '\t')
			if tabIdx <= 0 {
				continue
			}
			pageURL := line[:tabIdx]
			hexBlob := line[tabIdx+1:]

			host := compactHost(pageURL)
			fname := safeHostFilename(host)
			if fname == "" {
				continue
			}
			if _, ok := written[fname]; ok {
				continue
			}

			raw, err := hex.DecodeString(strings.TrimSpace(hexBlob))
			if err != nil || len(raw) < len(pngMagic) || !bytes.Equal(raw[:len(pngMagic)], pngMagic) {
				continue
			}

			dest := filepath.Join(cacheDir, fname)
			if err := os.WriteFile(dest, raw, 0o644); err == nil {
				written[fname] = struct{}{}
			}
		}
	}

	stamp := filepath.Join(cacheDir, ".synced")
	_ = os.WriteFile(stamp, []byte(time.Now().Format(time.RFC3339)+"\n"), 0o644)
}

func faviconSyncState(profiles []BrowserProfile, cacheDir string) (needsInit bool, needsRefresh bool) {
	stampInfo, err := os.Stat(filepath.Join(cacheDir, ".synced"))
	if err != nil {
		return true, false
	}
	stampTime := stampInfo.ModTime()
	for _, dbPath := range faviconPathsForProfiles(profiles) {
		if info, err := os.Stat(dbPath); err == nil && info.ModTime().After(stampTime) {
			return false, true
		}
	}
	return false, false
}

func resolveIconForURL(rawURL, cacheDir string) string {
	fname := safeHostFilename(compactHost(rawURL))
	if fname != "" {
		path := filepath.Join(cacheDir, fname)
		if _, err := os.Stat(path); err == nil {
			return path
		}
	}
	return "user-bookmarks"
}

func formatDisplayLines(items []BookmarkItem, includeHome bool, homeURL, cacheDir string) ([]string, map[string]string) {
	lines := make([]string, 0, len(items)+1)
	displayToURL := make(map[string]string, len(items)+1)

	if includeHome && homeURL != "" {
		homeLabel := fmt.Sprintf("⌂ Home  —  %s", compactHost(homeURL))
		lines = append(lines, homeLabel+"\x00icon\x1fgo-home")
		displayToURL[homeLabel] = homeURL
	}

	for _, item := range items {
		icon := "•"
		if item.Priority <= 1 {
			icon = "★"
		}
		host := compactHost(item.URL)
		var label string
		if item.Folder != "" {
			label = fmt.Sprintf("%s %s [%s]  —  %s", icon, item.Title, item.Folder, host)
		} else {
			label = fmt.Sprintf("%s %s  —  %s", icon, item.Title, host)
		}

		// Ensure uniqueness if two bookmarks share title + host
		if _, exists := displayToURL[label]; exists {
			label = fmt.Sprintf("%s (%s)", label, item.URL)
		}

		iconSpec := resolveIconForURL(item.URL, cacheDir)
		lines = append(lines, label+"\x00icon\x1f"+iconSpec)
		displayToURL[label] = item.URL
	}

	return lines, displayToURL
}

func resolveTypedInput(input, searchTemplate string) string {
	q := strings.TrimSpace(input)
	if q == "" {
		return ""
	}
	if strings.HasPrefix(q, "http://") || strings.HasPrefix(q, "https://") || strings.HasPrefix(q, "file://") {
		return q
	}
	if !strings.ContainsAny(q, " \t") {
		if strings.HasPrefix(q, "localhost") || strings.HasPrefix(q, "127.0.0.1") {
			return "http://" + q
		}
		if strings.Contains(q, ".") {
			return "https://" + q
		}
	}
	if searchTemplate == "" {
		searchTemplate = "https://duckduckgo.com/?q=%s"
	}
	return strings.ReplaceAll(searchTemplate, "%s", url.QueryEscape(q))
}

func runFuzzel(fuzzelBin, fuzzelConfig, prompt string, extraArgs, lines []string) (string, error) {
	args := []string{
		"--dmenu",
		"--prompt", prompt,
		"--placeholder", "Open bookmark, URL, or search...",
	}
	if fuzzelConfig != "" {
		args = append(args, "--config", fuzzelConfig)
	}
	args = append(args, extraArgs...)

	cmd := exec.Command(fuzzelBin, args...)
	cmd.Stdin = strings.NewReader(strings.Join(lines, "\n"))
	var stdout bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = os.Stderr

	if err := cmd.Run(); err != nil {
		return "", err
	}
	return strings.TrimRight(stdout.String(), "\r\n"), nil
}

func spawnDetached(argv []string) error {
	if len(argv) == 0 {
		return fmt.Errorf("empty command")
	}
	cmd := exec.Command(argv[0], argv[1:]...)
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	return cmd.Start()
}

func main() {
	fuzzelBin := flag.String("fuzzel", "fuzzel", "Path to fuzzel binary")
	fuzzelConfig := flag.String("fuzzel-config", "", "Path to fuzzel config file")
	sqliteBin := flag.String("sqlite3", "sqlite3", "Path to sqlite3 binary for extracting browser favicons")
	syncOnly := flag.Bool("sync-favicons", false, "Only refresh cached browser favicons and exit")
	homeURL := flag.String("home-url", "https://duckduckgo.com", "Fallback home URL when no browser is on the workspace")
	searchURL := flag.String("search-url", "https://duckduckgo.com/?q=%s", "Search URL template for non-URL queries")
	flag.Parse()

	home, err := os.UserHomeDir()
	if err != nil {
		os.Exit(1)
	}

	profiles := knownProfiles(home)
	cacheDir := faviconCacheDir(home)

	if *syncOnly {
		syncFavicons(*sqliteBin, profiles, cacheDir)
		return
	}

	if needsInit, needsRefresh := faviconSyncState(profiles, cacheDir); needsInit {
		syncFavicons(*sqliteBin, profiles, cacheDir)
	} else if needsRefresh {
		if selfExe, err := os.Executable(); err == nil {
			_ = spawnDetached([]string{selfExe, "--sync-favicons", "--sqlite3", *sqliteBin})
		}
	}

	active := detectNiriBrowser(profiles)
	if active == nil {
		active = detectHyprlandBrowser(profiles)
	}

	var items []BookmarkItem
	var prompt string
	includeHome := false

	if active != nil {
		prompt = active.Profile.Label + " › "
		items = loadProfileBookmarks(active.Profile.BookmarkPaths, 0)
		// If the active browser (e.g. Firefox) has no Chromium JSON bookmarks, fall back to primary bookmarks
		if len(items) == 0 {
			items = loadProfileBookmarks(profiles[0].BookmarkPaths, 0)
		}
	} else {
		prompt = "Web › "
		includeHome = true
		offset := 0
		for i, p := range profiles {
			profItems := loadProfileBookmarks(p.BookmarkPaths, offset)
			// Keep primary profile's full bookmarks, and bookmark bars from other profiles
			for _, it := range profItems {
				if i == 0 || it.Priority <= 1 {
					items = append(items, it)
				}
			}
			offset += len(profItems) + 1
		}
	}

	items = dedupeAndSort(items)
	lines, displayToURL := formatDisplayLines(items, includeHome, *homeURL, cacheDir)
	colorArgs := loadDMSColorArgs(home)

	selection, err := runFuzzel(*fuzzelBin, *fuzzelConfig, prompt, colorArgs, lines)
	if err != nil || strings.TrimSpace(selection) == "" {
		return
	}

	targetURL, ok := displayToURL[selection]
	if !ok {
		targetURL = resolveTypedInput(selection, *searchURL)
	}
	if targetURL == "" {
		return
	}

	if active != nil {
		argv := append(append([]string{}, active.Profile.LaunchCmd...), targetURL)
		_ = spawnDetached(argv)
		if active.Backend == "niri" {
			focusNiriWindow(active.WindowID)
		}
	} else {
		_ = spawnDetached([]string{"xdg-open", targetURL})
	}
}
