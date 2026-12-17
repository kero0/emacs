{
  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://kero0.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "kero0.cachix.org-1:uzu0+ZP6R1U1izim/swa3bfyEiS0TElA8hLrGXQGAbA="
    ];
  };
  inputs = {
    emacs-overlay.url = "github:nix-community/emacs-overlay";
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
      };
    };

    packages-logview = {
      url = "github:doublep/logview/android-mode";
      flake = false;
    };
    packages-ox-chameleon = {
      url = "github:tecosaur/ox-chameleon";
      flake = false;
    };
    packages-revealjs = {
      url = "github:hakimel/reveal.js/6.0.2";
      flake = false;
    };
  };
  outputs =
    inputs@{
      self,
      nixpkgs,
      emacs-overlay,
      git-hooks,
      ...
    }:
    let
      mkTrivialPkg =
        {
          pkgs,
          name,
          src ? inputs."packages-${name}",
          buildInputs ? [ ],
          extraFiles ? [ ],
        }:
        (
          (pkgs.trivialBuild {
            inherit buildInputs;
            pname = name;
            ename = name;
            version = "0.0.0";
            inherit src;
          }).overrideAttrs
            (old: {
              installPhase =
                old.installPhase
                + (builtins.concatStringsSep "\n" (map (s: ''cp -r "${s}" "$LISPDIR"'') extraFiles));
              passthru = (old.passthru or { }) // {
                treeSitter = true;
              };
            })
        );
      f =
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ emacs-overlay.overlay ];
            config.allowUnfreePredicate =
              pkg:
              builtins.elem (nixpkgs.lib.getName pkg) [
                "copilot-language-server"
              ];
          };
        in
        {
          ${system} = import nixpkgs {
            inherit system;
            overlays = [ emacs-overlay.overlay ];
          };
          packages.${system} = rec {
            base = pkgs.emacs-unstable-pgtk;
            fonts = pkgs.symlinkJoin {
              name = "fonts";
              pname = "fonts";
              paths = with pkgs; [
                nerd-fonts.jetbrains-mono
                noto-fonts

                freefont_ttf
                (pkgs.stdenvNoCC.mkDerivation {
                  pname = "Free Serif Avva Shenouda";
                  version = "1.0";
                  dontConfigure = true;
                  dontUnpack = true;
                  installPhase = ''
                    mkdir -p $out/share/fonts/truetype
                    cp ${
                      pkgs.fetchurl {
                        url = "https://github.com/kero0/emacs/raw/55c0ec77c56e909735fffadbee853d96c285294c/fonts/FreeSerifAvvaShenouda.ttf";
                        hash = "sha256-C30H3aWa1q7AzfbIFzh+B93WPzTm3hlftXhkKqZNXnM=";
                      }
                    } $out/share/fonts/truetype/FreeSerifAvvaShenouda.ttf
                  '';
                })
              ];
            };
            mkEmacs =
              {
                patches ? [ ],
              }:
              let
                src = pkgs.stdenv.mkDerivation {
                  pname = "emacs-config";
                  version = "1.0.0";
                  src = ./.;
                  inherit patches;
                  installPhase = ''
                    mkdir -p $out
                    cp -r ./* $out/
                  '';
                };
                dependencies = pkgs.symlinkJoin {
                  name = "dependnecies";
                  paths = import "${src}/dependencies.nix" pkgs;
                };
                early-default = mkTrivialPkg {
                  pkgs = pkgs.emacsPackagesFor base;
                  name = "early-default";
                  src = pkgs.runCommand "early-default" { } ''
                    mkdir -p $out
                    cp ${src}/config.org $out/config.org
                    ${base}/bin/emacs -Q --batch $out/config.org -f org-babel-tangle
                    mv $out/early-init.el $out/early-default.el
                    rm $out/config.org $out/config.el
                  '';
                };
                emacsWithPkgs = pkgs.emacsWithPackagesFromUsePackage {
                  config = "${src}/config.org";
                  defaultInitFile = true;
                  package = base;
                  alwaysEnsure = true;
                  alwaysTangle = true;
                  extraEmacsPackages = epkgs: [
                    dependencies
                    early-default
                    epkgs.modus-themes
                  ];
                  override = self: super: {
                    logview = super.logview.overrideAttrs { src = inputs.packages-logview; };
                    typst-ts-mode = super.typst-ts-mode.overrideAttrs (old: {
                      src = pkgs.runCommand old.src.name { } ''
                        mkdir pkg && cd pkg
                        tar xf ${old.src}
                        sed -i '/^;;;###autoload$/{N;/\n(define-compilation-mode/s/^;;;###autoload\n//}' */typst-ts-compile.el
                        tar cf $out --sort=name --owner=0 --group=0 --numeric-owner --mtime=@1 *
                      '';
                    });
                    ox-chameleon = mkTrivialPkg {
                      pkgs = self;
                      name = "ox-chameleon";
                      buildInputs = with self; [ engrave-faces ];
                    };
                    inherit early-default;
                  };
                };
              in
              pkgs.symlinkJoin {
                name = "emacs";
                pname = "emacs";
                paths = [ emacsWithPkgs ];
                nativeBuildInputs = [ pkgs.makeWrapper ];
                postBuild =
                  let
                    reexec = pkgs.writeShellScript "emacs-zsh-reexec" ''
                      if [ -z "$__EMACS_ZSHENV_LOADED" ]; then
                          export __EMACS_ZSHENV_LOADED=1
                          exec ${pkgs.zsh}/bin/zsh -l -c 'exec "$0" "$@"' "$0" "$@"
                      fi
                    '';
                  in
                  ''
                    for executable in $(ls $out/bin/* $out/Applications/*.app/Contents/MacOS/*); do
                      wrapProgram "$executable" \
                          --run 'source ${reexec}' \
                          --set MY_EMACS_PATH ${./.} \
                          --prefix PATH : ${emacsWithPkgs}/bin:${dependencies}/bin \
                          --set MY_TREESIT_PATH "${base.pkgs.treesit-grammars.with-all-grammars}/lib" \
                          --set FONTCONFIG_FILE ${
                            pkgs.makeFontsConf {
                              fontDirectories = [
                                "${fonts}/share/fonts"
                              ];
                            }
                          } \
                          --set OSFONTDIR "${fonts}/share/fonts" \
                          --set TYPST_FONT_PATHS "${fonts}/share/fonts" \
                          --set ASPELL_CONF 'dict-dir ${dependencies}/lib/aspell' \
                          --prefix DICPATH : "${dependencies}/share/hunspell" \
                          --set WORDLIST "${dependencies}/share/dict/words.txt" \
                          --set ORG_REVEAL_ROOT '${inputs.packages-revealjs}'

                    done
                  '';
                inherit (base) meta src version;
              };
            default = mkEmacs { };
          };
          devShells.${system}.default = pkgs.mkShell {
            inherit (self.checks.${system}.pre-commit-check) shellHook;
            buildInputs = [
              self.checks.${system}.pre-commit-check.enabledPackages
            ];
          };
          formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
          checks.${system} = {
            pre-commit-check = git-hooks.lib.${system}.run {
              src = ./.;
              hooks = {
                deadnix.enable = true;
                flake-checker.enable = true;
                statix = {
                  enable = true;
                  settings = {
                    ignore = [
                      ".direnv"
                    ];
                  };
                };

                nixfmt = {
                  enable = true;
                  package = self.formatter.${system};
                };
              };
            };
            package = self.packages.${system}.default;
          };
        };
    in
    nixpkgs.lib.foldl nixpkgs.lib.recursiveUpdate { } (
      map f [
        "x86_64-linux"
        "aarch64-darwin"
      ]
    );
}
