{
  description = "An empty flake template that you can adapt to your own environment";

  # Flake inputs
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1"; # Stable Nixpkgs (use 0.1 for unstable)
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Flake outputs
  outputs =
    { self, ... }@inputs:
    let
      # The systems supported for this flake's outputs
      supportedSystems = [
        "x86_64-linux" # 64-bit Intel/AMD Linux
        "aarch64-linux" # 64-bit ARM Linux
        "aarch64-darwin" # 64-bit ARM macOS
      ];

      overlays = [ (import inputs.rust-overlay) ];

      # Helper for providing system-specific attributes
      forEachSupportedSystem =
        f:
        inputs.nixpkgs.lib.genAttrs supportedSystems (
          system:
          f {
            inherit system;
            # Provides a system-specific, configured Nixpkgs
            pkgs = import inputs.nixpkgs {
              inherit system overlays;
              # Enable using unfree packages
              config.allowUnfree = true;
            };
          }
        );
    in
    {
      # Development environments output by this flake

      # To activate the default environment:
      # nix develop
      # Or if you use direnv:
      # direnv allow
      devShells = forEachSupportedSystem (
        { pkgs, system }:
        {
          # Run `nix develop` to activate this environment or `direnv allow` if you have direnv installed
          # NOTE: this stdenv will only work on x86 linux. Should I use the cross-compile directive instead?
          default = (pkgs.mkShell.override { stdenv = pkgs.gccMultiStdenv; }) {
            # The Nix packages provided in the environment
            packages = with pkgs; [
              # Add the flake's formatter to your project's environment
              self.formatter.${system}

              # Other packages
              (rust-bin.selectLatestNightlyWith (
                toolchain:
                toolchain.default.override {
                  extensions = [ "rust-src" "rust-analyzer" ];
                  targets = [ "x86_64-unknown-linux-gnu" ];
                }
              ))
              llvmPackages_21.llvm.dev
              llvmPackages_21.clang-unwrapped
              libclang.lib
              libxml2
              libelf
              helix
              fd
              ripgrep
              lldb
              pkg-config
              rustup
              nixd
            ];

            # Set any environment variables for your development environment
            env = {
              LLVM_SYS_211_PREFIX = "${pkgs.llvmPackages_21.llvm.dev}";
              BINDGEN_EXTRA_CLANG_ARGS = builtins.concatStringsSep " " [
                "-I${pkgs.lib.getDev pkgs.glibc_multi}/include"
                "-I${pkgs.libclang.lib}/lib/clang/${pkgs.libclang.version}/include"
                "-I${pkgs.libelf}/include"
              ];
              LIBCLANG_PATH = "${pkgs.libclang.lib}/lib";
              COLORTERM = "truecolor";
            };

            # Add any shell logic you want executed when the environment is activated
            shellHook = ''
              export PATH="$PATH:~/.cargo/bin"
              cargo install bpf-linker --no-default-features --features llvm-21
              cargo install cargo-generate --features vendored-openssl
            '';
          };
        }
      );

      # Nix formatter

      # This applies the formatter that follows RFC 166, which defines a standard format:
      # https://github.com/NixOS/rfcs/pull/166

      # To format all Nix files:
      # git ls-files -z '*.nix' | xargs -0 -r nix fmt
      # To check formatting:
      # git ls-files -z '*.nix' | xargs -0 -r nix develop --command nixfmt --check
      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-rfc-style);
    };
}
