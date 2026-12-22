{
  config,
  inputs,
  self,
  pkgs,
  pkgs-unstable,
  lib,
  ...
}:
{
  imports = [
    self.nixosModules.default
    self.nixosModules.pkgs-registry
    inputs.disko.nixosModules.default
  ];

  nix = {
    channel.enable = false;
    registry = {
      nixpkgs.flake = inputs.nixpkgs;
      nixpkgs-unstable.flake = inputs.nixpkgs-unstable;
    };
    settings = {
      flake-registry = "";
      nix-path = [ ];
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
        "auto-allocate-uids"
        "cgroups"
      ];
      auto-allocate-uids = true;
      extra-system-features = [ "uid-range" ];
      extra-sandbox-paths = [ "/dev/net" ];
      auto-optimise-store = true;
      warn-dirty = false;
      allowed-users = [ ];
      trusted-users = [
        "root"
        "@wheel"
      ];
      commit-lock-file-summary = "flake.lock: Update";
      allow-import-from-derivation = false;
      min-free = lib.mkDefault (4 * self.lib.GiB);
      max-free = lib.mkDefault (6 * self.lib.GiB);
      fallback = true;
    };
  };

  nixpkgs.flake.setNixPath = false;

  systemd.enableStrictShellChecks = true;

  time.timeZone = "Europe/Berlin";
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings =
      let
        de = "de_DE.UTF-8";
      in
      {
        LC_ADDRESS = de;
        LC_IDENTIFICATION = de;
        LC_MEASUREMENT = de;
        LC_MONETARY = de;
        LC_NAME = de;
        LC_NUMERIC = de;
        LC_PAPER = de;
        LC_TELEPHONE = de;
        LC_TIME = de;
      };
  };

  console.keyMap = "de-latin1-nodeadkeys";

  security.sudo.extraConfig = "Defaults pwfeedback";

  sops.secrets."seb-password".neededForUsers = true;
  users = {
    mutableUsers = false;
    users.seb = {
      isNormalUser = true;
      linger = true;
      description = "Sebastian Stork";
      hashedPasswordFile = config.sops.secrets."seb-password".path;
      extraGroups = [ "wheel" ];
    };
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  environment = {
    systemPackages = [
      (lib.hiPrio pkgs.uutils-coreutils-noprefix)
      pkgs.git
      pkgs.just
      pkgs.nh
      pkgs.dust
      pkgs.btop
      pkgs.jq
      pkgs.nix-output-monitor
      pkgs-unstable.herdr-core
    ];
  };

  custom = {
    sops.enable = true;
    programs.comma.enable = true;
    services = {
      auto-gc.enable = true;
      binary-cache-router.enable = true;
      sshd.enable = true;
      nh-deployment.enable = true;
    };
  };
}
