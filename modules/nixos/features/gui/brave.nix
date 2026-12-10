{
  config,
  lib,
  ...
}:
let
  cfg = config.amethelune.features.gui;
  aiClient = config.amethelune.features.ai.client;
  remote = aiClient.remoteHost;
  httpAllowlist = lib.unique (
    [
      "localhost"
      "127.0.0.1"
      config.amethelune.host.name
    ]
    ++ lib.optional (aiClient.enable && remote != null && remote != "") remote
    ++ lib.optional config.amethelune.features.tailscale.enable "[*.]ts.net"
  );
in
{
  config = lib.mkIf cfg.enable {
    # Declarative de-bloating and privacy/security hardening for Brave.
    # Scoped to /etc/brave/policies/managed so it does not affect Vivaldi or Chrome.
    # Verify active policies at `brave://policy`.
    environment.etc."brave/policies/managed/amethelune.json".text = builtins.toJSON {
      # Strip Brave proprietary extras (crypto, AI, VPN, rewards, news, talk)
      BraveRewardsDisabled = true;
      BraveWalletDisabled = true;
      BraveVPNDisabled = true;
      BraveAIChatEnabled = false;
      BraveNewsDisabled = true;
      BraveTalkDisabled = true;

      # Disable telemetry and background pings
      BraveP3AEnabled = false;
      BraveStatsPingEnabled = false;
      BraveWebDiscoveryEnabled = false;
      MetricsReportingEnabled = false;
      UrlKeyedAnonymizedDataCollectionEnabled = false;
      FeedbackSurveysEnabled = false;

      # Network & isolation hardening
      HttpsOnlyMode = "force_enabled";
      HttpAllowlist = httpAllowlist;
      WebRtcIPHandling = "disable_non_proxied_udp";
      SitePerProcess = true;
      NetworkPredictionOptions = 2;
      BlockThirdPartyCookies = true;

      # Disable browser-stored PII & commerce probes
      PasswordManagerEnabled = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
      PaymentMethodQueryEnabled = false;
      ShoppingListEnabled = false;
      PromotionsEnabled = false;

      # Auto-wipe history, cookies, site data, and cache on exit
      # (preserves bookmarks, extensions, and browser settings)
      ClearBrowsingDataOnExitList = [
        "browsing_history"
        "download_history"
        "cookies_and_other_site_data"
        "cached_images_and_files"
        "hosted_app_data"
      ];

      # Block hardware/sensor & prompt attack surface by default (2 = block)
      DefaultGeolocationSetting = 2;
      DefaultNotificationsSetting = 2;
      DefaultSensorsSetting = 2;
      DefaultSerialGuardSetting = 2;
      DefaultWebUsbGuardSetting = 2;
      DefaultWebBluetoothGuardSetting = 2;
    };
  };
}
