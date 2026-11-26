{
  config,
  lib,
  pkgs,
  llm-agents,
  # nixos-unstable 是 flake specialArgs 里传进来的输入；函数参数不写就用不到，
  # `...` 只是「允许有别的参数」，不会把名字绑成变量。
  nixos-unstable,
  ...
}: let
  # 本仓库钉的 nixos-26.05 只有 emacs30；emacs31 从 nixos-unstable 取。
  # 抽成 let：下面既要 emacs31 本体（override），也要它的包集
  # （emacs31.pkgs.treesit-grammars）。
  system = pkgs.stdenv.hostPlatform.system;
  emacs31 = nixos-unstable.legacyPackages.${system}.emacs31;
in {
  # ── allowUnfree 谓词: 只为 claude-code 开洞 (2026-10-26) ──────────────
  # 在此之前本机**没有**开过 unfree: claude-code 一直从 llm-agents 的
  # 包集合取 (它的 nixpkgs 已预评过 allowUnfree, 跨 flake 的包进了我们的
  # buildEnv 后不再二次校验)。2026-10-26 用户要求降级到 2.1.287, 而
  # llm-agents 的提交历史里没有 2.1.287 (…299 → 2.1.273, 跨过去了), 只能
  # 在本仓库自己打包 (见 modules/overlays/default.nix), 这个包走**我们的**
  # pkgs → 立刻撞上 meta.license.unfree 的 eval 断言:
  #   Package ‘claude-code-2.1.287’ has an unfree license
  # 用谓词而不是 allowUnfree = true: 只放行 claude-code, 其余 unfree 包
  # (以及将来误引入的) 照样在 eval 期被拦下。
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (pkg.pname or "") [
      "claude-code"
    ];

  # Packages installed in system profile. To search by name, run:
  # $ nix-env -qaP | grep wget
  #
  # 2026-08: prompt 改用 sindresorhus/pure (经 antidote 加载,见 modules/shell/)；
  # fzf/atuin 安装在 modules/shell/；direnv 由 programs.direnv.enable 自动提供;
  # taskwarrior3/taskwarrior-tui/vit 已迁移 htask, 遗留已删。
  #
  # tmux (2026-08): moved to modules/programs/tmux.nix — programs.tmux.enable
  # ships a wrapped tmux (-f /etc/tmux.conf); a bare pkgs.tmux here would collide.
  # Homebrew takeover (2026-08): CLI tools migrated here from brew.
  # imagemagick migrated from brew imagemagick-full 2026-09-03: nixpkgs 26.05
  # default has heic/jxl/webp/raw/rsvg/tiff delegates + ghostscript override
  # (PDF delegate parity with brew full) in the entry below.
  # ffmpeg-full 不要再引入（2026-08 删除）；普通 ffmpeg 2026-10-07 起改用
  # Homebrew 版（modules/system/homebrew.nix 的 brews）。
  #
  # Overlays (openmp empty-patch filter, opencode codesign fix, atuin from
  # unstable with search patch) live in modules/overlays/.
  environment.systemPackages = with pkgs;
    [
      superfile
      # spf → superfile（PATH 级，2026-11-13）
      # 上游 1.3.x 起命令名改为 superfile（发布物 superfile-<os>-<ver>，nixpkgs
      # meta.mainProgram = "superfile"），只提供 bin/superfile；旧文档/肌肉记忆里的
      # `spf` 因此变成 command not found。这里补回 spf 这个名字。
      # 用 runCommand 单独建包：本体会提供 bin/superfile，直接在同 buildEnv 里 ln 会碰撞。
      (runCommand "spf-is-superfile" { } ''
        mkdir -p $out/bin
        ln -s ${superfile}/bin/superfile $out/bin/spf
      '')
      visidata
      helix
      neovim
      # vi / vim → neovim (PATH 级: 任何 shell、脚本、agent 一致)
      # 起因 (2026-09-13): alias vi=nvim 只写在 environment.shellAliases →
      # nix-darwin 生成到 /etc/zprofile, **只有登录 shell** 才读; herdr pane /
      # tmux / bash / 脚本里的 `vi` 全都落到 pkgs.vim 的真 vim 上
      # (实测 herdr pane: __ETC_ZPROFILE_SOURCED=unset, 无 alias)。
      # neovim 只提供 bin/nvim, 故这里补 vi/vim 两个符号链接;
      # 同时从列表里删掉 pkgs.vim(它也提供 bin/vi|vim, 同 profile buildEnv 会碰撞)。
      (runCommand "vi-is-nvim" {} ''
        mkdir -p $out/bin
        ln -s ${neovim}/bin/nvim $out/bin/vi
        ln -s ${neovim}/bin/nvim $out/bin/vim
      '')
      fastfetch
      wget
      curl
      bat
      # nxd: /etc/nix-darwin 的 ASCII TUI（Rust，零依赖，源码在 pkgs/nxd/）。
      # 取代原来的 zsh 函数 + fzf 菜单；安装子菜单也已内置（nix-search + brew，
      # 见 pkgs/nxd/src/install.rs）。
      (callPackage ../../pkgs/nxd { })
      eza
      himalaya
      neomutt
      isync
      yazi
      # yt-dlp 2026-10-07 迁到 Homebrew（用户要求）：brew 版 pypi_packages 带
      # curl-cffi (--impersonate chrome) + yt-dlp-ejs，依赖 deno；
      # 声明在 modules/system/homebrew.nix 的 brews。见 AGENTS.md 规则 4 例外。
      # ffmpeg 2026-10-07 迁到 Homebrew（用户要求）：brew 版 9.x 含 ffmpeg/ffprobe/ffplay，
      # 声明在 modules/system/homebrew.nix 的 brews。见 AGENTS.md 规则 4 例外。
      (imagemagick.override {ghostscriptSupport = true;}) # image toolkit (magick/convert); from brew imagemagick-full 2026-09-03; ghostscript = PDF delegate parity
      # omniwm removed 2026-09-01 (unused)
      # Emacs 31 (2026-11-26 从 emacs30 升上来, 用户要求去掉 Emacs 30 兼容层):
      # 本仓库钉的 nixos-26.05 只有 emacs30, 所以从 nixos-unstable 输入取
      # emacs31(31.1), 和 atuin/codex 那几个一样走 unstable 输入;
      # macOS 侧 GUI 仍由 nix-darwin 链到 /Applications/Nix Apps/Emacs.app。
      # ⚠️ init.el 里为 Emacs 30 写的兜底(frame-initial-p 兼容、
      # replace-region-contents 传 lambda)随后已删, Emacs 30 不再保证可用。
      (emacs31.override {
        withXwidgets = true;
        withXinput2 = true;
      }) # Emacs 31.1 + xwidget-webkit (内嵌浏览器, 跑 CSS/JS); GUI at /Applications/Nix Apps/Emacs.app
      fd
      nmap
      alejandra
      ghostty-bin
      zed-editor
      mdcat
      opencode
      nix-search-cli
      cliamp
      pi-coding-agent
      herdr
      cinny-desktop
      codex
      chezmoi # dotfile manager (declarative ~/ config); dotfiles repo TBD
      age # chezmoi 敏感文件加密 (dotfiles repo 用)
      nushell
      zellij
      opencode
      tree
      qemu # 通用机器模拟器/虚拟化 (qemu-system-*/qemu-img) 2026-10-02 per user request;
      #      darwin 构建 = --enable-cocoa + --enable-hvf (Apple Hypervisor)，全 softmmu 目标，
      #      无 linux-user (qemu-x86_64 那套 platforms 仅 linux/freebsd/o*b); nixpkgs 非 brew (铁律 4)

      # ── Migrated from Homebrew ────────────────────────────────────────
      antidote # zsh plugin manager (replaces /opt/homebrew/opt/antidote)
      cmake
      # clang-format / clang-tidy / clangd (LLVM 21, 2026-11-26 加, 按用户要求
      # 从 ~/.nix-profile 迁到系统 profile): Emacs 的 C-c F(格式化) 和 eglot/
      # clangd(补全) 都用它。此前 ~/.nix-profile 装过一份, 已 `nix profile
      # remove`。
      # ⚠️ 它会遮住 /usr/bin/clangd(Apple 版, 只随 CLT 存在但不在 PATH)。
      # 已验证 nix clangd 能正确吃 Xcode SDK(`clangd --check` 里 isysroot
      # 指到 Xcode-beta 的 MacOSX.sdk), eglot 连接与补全正常, 不丢系统头文件。
      clang-tools
      # pyright (2026-11-26): Emacs 里 Python 的 LSP（eglot + pyright-langserver）。
      # 之前 python 只有语法高亮、没有补全/诊断。Node 版、自带类型库，
      # 不需要另外装 python 侧的 LSP 包；Python 解释器用 Homebrew 的 3.14。
      pyright
      # tree-sitter grammars (2026-11-26)：Emacs 的 c-ts-mode / python-ts-mode
      # 需要对应的 .dylib。装进系统 profile 的 lib/，Emacs 通过
      # treesit-extra-load-path 找到（见 emacs-config/lisp/platform-macos.el）。
      # 只挑用得到的语言，with-all-grammars 会把上百个都拉下来。
      (emacs31.pkgs.treesit-grammars.with-grammars
        (p: [p.tree-sitter-c p.tree-sitter-cpp p.tree-sitter-python]))
      delta # git-delta
      jq
      lazygit
      gh # GitHub CLI: GhosttyEXTREME 的 Git panel 栏位(PR/checks)靠它读 (2026-10-09 加; nixpkgs 铁律 4, 不走 brew)
      nb
      ntfy
      poppler-utils # pdftotext, pdfinfo, ... (poppler is the GLib lib)
      resvg
      ripgrep
      _7zz # 7-Zip CLI (binary is `7zz`; replaces brew sevenzip)
      socat
      # ccs (ccfullsearch 0.16.0, 2026-10-11): Claude Code 插件
      # ccs@ccfullsearch 的 CLI, 检索本机 Claude Code / Codex / Opencode 历史
      # 会话; 插件 skill 要求 ccs 在 PATH。不在 nixpkgs → 派生见
      # modules/overlays/default.nix (pin 上游 release 资产)。
      ccfullsearch

      # claude-code: 2026-10-26 起**不再**取 llm-agents 的版本 —— 用户要求
      # 钉在 2.1.287 (llm-agents 当前是 2.1.310, 且其提交历史里没有 2.1.287)。
      # 改由 modules/overlays/default.nix 的 claude-code overlay 提供
      # (同款 GCS 二进制 + 同款 wrapper flag), 这里用 pkgs.claude-code 引用
      # **必须**放在 llm-agents 那个 `with` 块之外, 否则会被 llm-agents 的
      # 2.1.310 同名属性覆盖回旧值。用户要回新版时: 删 overlay, 把这一行
      # 挪回下面的 llm-agents 列表。
      claude-code

      # ── AI coding agents (numtide/llm-agents.nix) ──────────────────────
      # Pulled from llm-agents' own pinned nixpkgs-unstable (not our stable
      # 26.05). claude-code is meta.license.unfree, but cross-flake package
      # refs are pre-evaluated by llm-agents' nixpkgs so our (absent)
      # allowUnfree does not gate them -- verified via
      #   nix build --dry-run github:numtide/llm-agents.nix#claude-code
      # Browse the full list: nix run github:numtide/llm-agents.nix
    ]
    ++ (with llm-agents.packages.${pkgs.stdenv.hostPlatform.system}; [
      gemini-cli
      crush # glamourous AI coding agent (charmbracelet/crush)
      # qwen-code 的 npmDeps FOD (prefetch-npm-deps, isahc) 直连 registry.npmjs.org
      # 拉 ~2400 个 tarball, 但该 fetcher 的一次性 isahc send() **不读任何代理环境变量**
      # (已三重验证: 源码无 proxy 调用 / 进程环境里有 https_proxy 但仍直连 / netstat 不见 7890 连接),
      # 而 registry.npmjs.org 在国内被 GFW 干扰, 直连丢包率约 40%。
      #
      # 解法: 用 NIX_NPM_REGISTRY_OVERRIDES 把 registry.npmjs.org 重写到一个**本地 HTTPS
      # 反向代理** (127.0.0.1:443, 自签证书; FOD 里 SSL_CERT_FILE=/no-cert-file.crt ->
      # isahc 走 DANGER_ACCEPT_INVALID_CERTS, 直接接受自签证书)。本地代理再走 clash
      # (127.0.0.1:7890) 拉 npmjs 全量 (含 npmmirror CDN 未同步的 mobilecli 等 gap 包)。
      #
      # override 值用**非特殊 scheme** "myproto://127.0.0.1": url crate 对非特殊 scheme 的
      # mirror_url.path() 返回空串 "", 拼接 "" + "/pkg/-.tgz" = 单斜杠; set_host("127.0.0.1")
      # 设 host, scheme/端口保留原值 (https/443)。故 fetcher 实际请求 https://127.0.0.1/...
      # (实测: Replaced URL ... with https://127.0.0.1/@adobe/...)
      #
      # **hash 稳定**: cache.put 存的 url/key 用的是 lockfile 原 package.url
      # (registry.npmjs.org, 见 prefetch-npm-deps main.rs L458), override 只改 fetch 用的临时
      # url, 不改缓存内容 -> 输出 nar hash == 声明的 npmDepsHash, 无需重算。
      #
      # 注入方式: fetchNpmDeps 把 npmRegistryOverridesString 已 eager 进 env.NIX_NPM_REGISTRY_OVERRIDES
      # (prefetch-npm-deps/default.nix), 设函数参数不生效, 必须用 overrideAttrs 改 env attr。
      # 构建期间需先启动本地代理: 见 scripts/npm-proxy-build.sh
      # 2026-10-25: 上游 qwen-code 已改用 pnpm (npmDeps = null)。这个 npm registry
      # 覆盖只在 npmDeps 存在时生效; 为 null 时保持原包不动, 否则 eval 报
      # "expected a set but found null"。将来上游换回 npm 会自动恢复。
      (qwen-code.overrideAttrs (old:
        if old ? npmDeps && old.npmDeps != null
        then {
          npmDeps = old.npmDeps.overrideAttrs (final: {
            env =
              (final.env or {})
              // {
                NIX_NPM_REGISTRY_OVERRIDES = builtins.toJSON {
                  "registry.npmjs.org" = "myproto://127.0.0.1";
                };
              };
          });
        }
        else {}))
    ]);

  # ── LANG (2026-08-14) ────────────────────────────────────────────────
  # macOS 系统 locale 是 en_CN (无效); Emacs NS 端口在 LANG 未设置时
  # 从系统读 locale → 启动警告 "LANG=en_CN.UTF-8 cannot be used"。
  # environment.variables 写入 launchd 环境, GUI 应用 (Dock 启动的 Emacs)
  # 都需要这里显式设置; 终端 shell 的 LANG 在 shell/env.nix 里。
  environment.variables.LANG = "en_US.UTF-8";
}
