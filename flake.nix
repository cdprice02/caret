{
  description = "caret — a zero-subprocess minimal shell prompt (zsh, bash, fish, PowerShell)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs = {
    self,
    nixpkgs,
    ...
  }: let
    supportedSystems = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
    forAllSystems = f: nixpkgs.lib.genAttrs supportedSystems (system: f system);
  in {
    packages = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      default = pkgs.stdenvNoCC.mkDerivation {
        pname = "caret";
        version = "0.1.0";
        src = self;
        dontBuild = true;
        installPhase = ''
          mkdir -p $out/share/caret
          cp caret.zsh caret.bash caret.fish caret.ps1 $out/share/caret/
        '';
        meta = {
          description = "Zero-subprocess minimal shell prompt: directory + git branch + exit-status arrow";
          license = pkgs.lib.licenses.mit;
          platforms = pkgs.lib.platforms.all;
        };
      };
    });

    checks = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      zsh-tests =
        pkgs.runCommand "caret-zsh-tests" {
          buildInputs = [pkgs.bats pkgs.zsh pkgs.git pkgs.bash];
        } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          bats tests/zsh.bats
          touch $out
        '';
      bash-tests =
        pkgs.runCommand "caret-bash-tests" {
          buildInputs = [pkgs.bats pkgs.bash pkgs.git];
        } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          bats tests/bash.bats
          touch $out
        '';
      fish-tests =
        pkgs.runCommand "caret-fish-tests" {
          buildInputs = [pkgs.fish pkgs.git pkgs.bash];
        } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          fish tests/fish_test.fish
          touch $out
        '';
      cross-shell-tests =
        pkgs.runCommand "caret-cross-shell-tests" {
          buildInputs = [pkgs.zsh pkgs.bash pkgs.fish pkgs.git];
        } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          bash tests/cross-shell.sh
          touch $out
        '';
    });

    homeManagerModules.default = {
      config,
      lib,
      pkgs,
      ...
    }:
      with lib; let
        cfg = config.programs.caret;
        caretPkg = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      in {
        options.programs.caret = {
          enable = mkEnableOption "caret, the zero-subprocess minimal prompt";
          enableZshIntegration = mkOption {
            type = types.bool;
            default = true;
            description = "Source caret.zsh in zsh.";
          };
          enableBashIntegration = mkOption {
            type = types.bool;
            default = true;
            description = "Source caret.bash in bash.";
          };
          enableFishIntegration = mkOption {
            type = types.bool;
            default = true;
            description = "Source caret.fish in fish.";
          };
          truncationLength = mkOption {
            type = types.int;
            default = 3;
            description = "Number of trailing path components to show (0 = full path).";
          };
          showGitOp = mkOption {
            type = types.bool;
            default = true;
            description = "Show an indicator for in-progress rebase/merge/cherry-pick/bisect.";
          };
          arrow = mkOption {
            type = types.str;
            default = "❯";
            description = "Arrow glyph shown after the prompt segments.";
          };
        };

        config = mkIf cfg.enable {
          home.packages = [caretPkg];

          home.sessionVariables = {
            CARET_TRUNC_LEN = toString cfg.truncationLength;
            CARET_SHOW_GITOP =
              if cfg.showGitOp
              then "1"
              else "0";
            CARET_ARROW = cfg.arrow;
          };

          programs.zsh.initContent = mkIf (cfg.enableZshIntegration && config.programs.zsh.enable) (
            mkAfter ''
              source ${caretPkg}/share/caret/caret.zsh
            ''
          );

          programs.bash.initExtra = mkIf (cfg.enableBashIntegration && config.programs.bash.enable) (
            mkAfter ''
              source ${caretPkg}/share/caret/caret.bash
            ''
          );

          programs.fish.interactiveShellInit = mkIf (cfg.enableFishIntegration && config.programs.fish.enable) (
            mkAfter ''
              source ${caretPkg}/share/caret/caret.fish
            ''
          );
        };
      };

    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
  };
}
