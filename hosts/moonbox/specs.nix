# Hardware specs for host 'moonbox' (128 GiB unified-memory AMD miniPC).
# Re-generate on the machine with: `just detect-specs moonbox`
{ ... }:
{
  amethelune.host.specs = {
    ramGB = 62;
    vramGB = 64;
    gpu = "amd";
    cpuVendor = "amd";
    cpuCores = 16;
    hasThunderbolt = true;
    unifiedMemory = true;
  };
}
