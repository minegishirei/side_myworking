# side_myworking

macOS / Linux / Windows 用の個人設定です。シェル設定、VS Code の設定・拡張機能、開発用 CLI ツールをまとめています。

## macOS

One-command install (downloads the repository to `~/side_myworking` if needed):

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/minegishirei/side_myworking/refs/heads/main/install.sh)"
```

Or clone it yourself and run the installer:

```sh
git clone https://github.com/minegishirei/side_myworking.git ~/side_myworking
cd ~/side_myworking
./install.sh
```

curl のワンコマンド方式は、`~/side_myworking` がなければcloneし、既存のチェックアウトが古い・不完全なら日時付きバックアップに退避してから新しいものをcloneします。ローカルの変更もバックアップ内に残ります。新しいcloneが完了するまでは既存ディレクトリに触れず、失敗時は既存データを保持します。インストーラーは Homebrew がなければ公式インストーラーを使って導入し、[dotfiles/Brewfile](dotfiles/Brewfile) のツールをインストールします。既存の `.bashrc` / `.zshrc` / `.bash_profile` には必要な読み込み行だけを追加します。VS Code の設定・キーバインドは既存内容を日時付きバックアップで保全し、不足項目だけを追記します。新しいターミナルを開くとシェル設定が反映されます。

Homebrew の tap・formula・cask は一件ずつインストールし、失敗しても次の項目に進みます。Terraform は HashiCorp の公式 tap から導入します。Homebrew がtapの信頼を求めた場合は、内容を確認してから `brew trust --formula hashicorp/tap/terraform` を実行し、インストーラーを再実行してください。項目ごとの結果を表示し、失敗があれば最後にまとめて通知します。パッケージに失敗してもシェルとVS Codeの設定・拡張機能は続けて処理します。

VS Code の `code` コマンドが使える場合は、設定と [dotfiles/extensions.txt](dotfiles/extensions.txt) の拡張機能も反映します。VS Code を使わない場合、設定・拡張機能の処理はスキップされます。

## Linux

```sh
git clone https://github.com/minegishirei/side_myworking.git ~/side_myworking
cd ~/side_myworking
./install.sh
```

Linux は `apt-get`、`dnf`、`pacman`、`apk` のうち利用できるものを使って主要なCLIツールを個別に導入します。導入に失敗した項目は記録して処理を継続します。

VS Code の設定は OS ごとの標準ユーザー設定ディレクトリを検出します。既存の `settings.json` はバックアップし、リポジトリ側のキーのうち存在しないものだけを追記します。既存キーの値は上書きしません。`keybindings.json` は配列内に重複しない項目だけを追加します。

## Windows

PowerShell から次を実行します。VS Code 設定は上書き前にバックアップされます。Windows では設定をコピーするため、その後リポジトリ側の変更を反映するには再実行してください。

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/minegishirei/side_myworking/refs/heads/main/win_install.ps1 | iex"
```

Git が必要です。既存の `~/side_myworking` は削除・更新しません。VS Code の CLI (`code`) が見つからない場合は、リポジトリの取得だけを行います。

## 設定の内容

- `.bashrc` / `.zshrc`: 共通設定を読み込み、vi モード、Starship、zoxide、使える場合の eza などを有効化
- `settings.json` / `keybindings.json`: Vim 操作を中心にした VS Code 設定と安全寄りの編集・保存設定
- `Brewfile`: AWS CLI、Git、Terraform、検索・整形ツールなどの開発用 CLI
- `extensions.txt`: VS Code 拡張機能一覧

シェル設定では、利用可能な場合に `ls`→`eza`、`cat`→`bat`、`man`→`tldr`、`du`→`dust`、`df`→`duf`、`ps`→`procs`、`top`→`btm` と表示を置き換えます。`git diff` は `delta` 表示になります。Markdown は `md file.md` で `glow` 表示できます。パッケージのインストールに失敗した場合は該当のエイリアスを設定せず、元のコマンドをそのまま使えます。元の実行ファイルを使う場合は `command cat` / `command ps` のように `command` を付けてください。`man` の詳しいマニュアルには `command man` を使えます。

追加の VS Code 拡張機能は、Git履歴、TODO一覧、インデント/TOML/GitHub Actionsの表示支援です。保存時の自動フォーマットは全言語で無効です。必要な場合は手動でフォーマットできます。

VSCodeVimの挿入モードで`tt`と入力すると、`- [ ] : `に置き換わります。文章中で連続した`tt`を入力したい場合は、このマッピングを一時的に無効にしてください。

自動コミットや Terraform の自動実行は設定していません。コマンドは実行内容を確認してから手動で行ってください。
