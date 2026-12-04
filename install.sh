#!/usr/bin/env bash

set -euo pipefail

SCRIPT_PATH="${BASH_SOURCE[0]:-}"
if [[ -z "$SCRIPT_PATH" || ! -f "$SCRIPT_PATH" ]]; then
  REPO_PATH="$HOME/side_myworking"

  if [[ -f "$REPO_PATH/install.sh" && -f "$REPO_PATH/dotfiles/Brewfile" ]]; then
    exec /bin/bash "$REPO_PATH/install.sh" "$@"
  fi

  if [[ -e "$REPO_PATH" ]]; then
    printf '%s exists but is not a usable side_myworking checkout; it was left unchanged.\n' "$REPO_PATH" >&2
    exit 1
  fi

  if ! command -v git >/dev/null 2>&1; then
    printf 'Git is required to download side_myworking; install Git and try again.\n' >&2
    exit 1
  fi

  git clone https://github.com/minegishirei/side_myworking.git "$REPO_PATH"
  exec /bin/bash "$REPO_PATH/install.sh" "$@"
fi

DOTFILES_DIR="$(cd -- "$(dirname -- "$SCRIPT_PATH")" && pwd -P)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf 'This installer is for macOS. Your files have not been changed.\n' >&2
  exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
  printf 'Homebrew is not installed. Installing it now...\n'
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

if ! command -v brew >/dev/null 2>&1; then
  for brew_path in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -x "$brew_path" ]]; then
      eval "$("$brew_path" shellenv)"
      break
    fi
  done
fi

if ! command -v brew >/dev/null 2>&1; then
  printf 'Homebrew is not available on PATH; stopping without installing packages.\n' >&2
  exit 1
fi

brew bundle --file="$DOTFILES_DIR/dotfiles/Brewfile"

add_shell_config() {
  local rc_file="$1"
  local config_file="$2"
  local escaped_config

  mkdir -p "$(dirname "$rc_file")"
  touch "$rc_file"

  if grep -Fq "$DOTFILES_DIR/dotfiles/$config_file" "$rc_file" ||
    { [[ "$config_file" == ".bashrc" ]] &&
      grep -Fq "#working_alreadysetup" "$rc_file" &&
      grep -Fq "side_myworking/dotfiles/.bashrc" "$rc_file"; }; then
    printf '%s already loads the side_myworking configuration.\n' "$rc_file"
    return
  fi

  printf -v escaped_config '%q' "$DOTFILES_DIR/dotfiles/$config_file"
  {
    printf '\n# >>> side_myworking >>>\n'
    printf 'source %s\n' "$escaped_config"
    printf '# <<< side_myworking <<<\n'
  } >> "$rc_file"
  printf 'Added the side_myworking configuration to %s.\n' "$rc_file"
}

add_shell_config "$HOME/.bashrc" ".bashrc"
add_shell_config "$HOME/.zshrc" ".zshrc"

if [[ ! -f "$HOME/.bash_profile" ]] ||
  ! grep -Eq '(^|[[:space:]])(source|\.)[[:space:]].*\.bashrc' "$HOME/.bash_profile"; then
  add_shell_config "$HOME/.bash_profile" ".bashrc"
fi

link_vscode_file() {
  local source_file="$1"
  local target_file="$2"
  local backup_file

  mkdir -p "$(dirname "$target_file")"

  if [[ -L "$target_file" ]] && [[ "$(readlink "$target_file")" == "$source_file" ]]; then
    printf '%s is already linked.\n' "$target_file"
    return
  fi

  if [[ -e "$target_file" || -L "$target_file" ]]; then
    backup_file="$target_file.backup.$(date '+%Y%m%d-%H%M%S')"
    mv "$target_file" "$backup_file"
    printf 'Preserved the previous file at %s.\n' "$backup_file"
  fi

  if ! ln -s "$source_file" "$target_file"; then
    if [[ -n "${backup_file:-}" && ( -e "$backup_file" || -L "$backup_file" ) ]]; then
      mv "$backup_file" "$target_file"
    fi
    printf 'Could not link %s; the previous file was restored if one existed.\n' "$target_file" >&2
    return 1
  fi
  printf 'Linked %s.\n' "$target_file"
}

if command -v code >/dev/null 2>&1; then
  vscode_user_dir="$HOME/Library/Application Support/Code/User"
  link_vscode_file "$DOTFILES_DIR/dotfiles/settings.json" "$vscode_user_dir/settings.json"
  link_vscode_file "$DOTFILES_DIR/dotfiles/keybindings.json" "$vscode_user_dir/keybindings.json"

  while IFS= read -r extension || [[ -n "$extension" ]]; do
    [[ -z "$extension" || "$extension" == \#* ]] && continue
    code --install-extension "$extension"
  done < "$DOTFILES_DIR/dotfiles/extensions.txt"
else
  printf 'The VS Code CLI (code) was not found; skipping VS Code setup.\n'
fi

printf '\nInstallation complete. Open a new terminal to load the shell configuration.\n'
