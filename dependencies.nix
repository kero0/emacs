pkgs:
with pkgs;
[
  # basics
  fontconfig
  bashInteractive
  curl
  fd
  fontconfig
  gnutls
  imagemagick
  plantuml
  prettier
  (ripgrep.override { withPCRE2 = true; })
  unzip
  wget
  zstd.bin
  zstd

  # spell
  enchant
  (aspellWithDicts (dicts: with dicts; [ en ]))
  hunspellDicts.en_US
  (scowl.override { singleWordlist = "en-us 60"; })

  ghostscript

  # nix
  nil
  nixfmt

  # python
  (python3.withPackages (
    ps: with ps; [
      # default for python
      debugpy
      pipx

      # handy for org-mode src blocks
      ipython
      matplotlib
      numpy
      pandas

      # jupyter notebooks
      jupyter
      jupytext
      nbformat
    ]
  ))
  poetry

  pyrefly
  ruff

  # jupyter notebooks
  pandoc

  # typst
  typst

  msmtp
]
++ lib.optionals (!stdenv.hostPlatform.isLinux) [
  coreutils-prefixed
  gnused
]
++ (if stdenv.hostPlatform.isDarwin then [ terminal-notifier ] else [ libnotify ])
