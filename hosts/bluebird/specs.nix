# Hardware specs for host 'bluebird'.
# Re-generate on the machine with: `just detect-specs bluebird`
{ ... }:
{
  amethelune.host.specs = {
    ramGB = 16;
    vramGB = 4;
    gpu = "amd";
    cpuVendor = "amd";
    cpuCores = 12;
    hasThunderbolt = false;
    unifiedMemory = false;
  };
}
