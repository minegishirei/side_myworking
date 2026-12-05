#!/usr/bin/env bash

set -euo pipefail

SCRIPT_PATH="${BASH_SOURCE[0]:-}"
if [[ -z "$SCRIPT_PATH" || ! -f "$SCRIPT_PATH" ]]; then
  REPO_PATH="$HOME/side_myworking"

  if ! command -v git >/dev/null 2>&1; then
    printf 'Git is required to download side_myworking; install Git and try again.\n' >&2
    exit 1
  fi

  if [[ -f "$REPO_PATH/install.sh" && -f "$REPO_PATH/dotfiles/Brewfile" && -e "$REPO_PATH/.git" ]] &&
    remote_revision="$(git ls-remote https://github.com/minegishirei/side_myworking.git refs/heads/main | awk 'NR == 1 { print $1 }')"; then
    local_revision="$(git -C "$REPO_PATH" rev-parse HEAD 2>/dev/null || true)"
    if [[ -n "$remote_revision" && "$local_revision" == "$remote_revision" ]]; then
      exec /bin/bash "$REPO_PATH/install.sh" "$@"
    fi
  fi

  STAGING_DIR="$(mktemp -d "$HOME/.side_myworking-install.XXXXXX")"
  if ! git clone https://github.com/minegishirei/side_myworking.git "$STAGING_DIR/checkout"; then
    printf 'Could not clone side_myworking. The existing directory was not changed; temporary files are at %s.\n' "$STAGING_DIR" >&2
    exit 1
  fi

  if [[ ! -f "$STAGING_DIR/checkout/install.sh" || ! -f "$STAGING_DIR/checkout/dotfiles/Brewfile" ]]; then
    printf 'The downloaded checkout is incomplete. The existing directory was not changed; files are at %s.\n' "$STAGING_DIR" >&2
    exit 1
  fi

  if [[ -e "$REPO_PATH" || -L "$REPO_PATH" ]]; then
    BACKUP_PATH="$REPO_PATH.backup.$(date '+%Y%m%d-%H%M%S').$$"
    if [[ -e "$BACKUP_PATH" || -L "$BACKUP_PATH" ]]; then
      printf 'Backup path already exists: %s. The existing directory was not changed.\n' "$BACKUP_PATH" >&2
      exit 1
    fi
    mv "$REPO_PATH" "$BACKUP_PATH"
    printf 'Preserved the previous checkout at %s.\n' "$BACKUP_PATH"
  fi

  if ! mv "$STAGING_DIR/checkout" "$REPO_PATH"; then
    if [[ -n "${BACKUP_PATH:-}" && ( -e "$BACKUP_PATH" || -L "$BACKUP_PATH" ) ]]; then
      mv "$BACKUP_PATH" "$REPO_PATH"
      printf 'Could not install the new checkout; restored the previous directory.\n' >&2
    fi
    printf 'Could not move the new checkout into place. Temporary files are at %s.\n' "$STAGING_DIR" >&2
    exit 1
  fi
  rmdir "$STAGING_DIR"

  exec /bin/bash "$REPO_PATH/install.sh" "$@"
fi

DOTFILES_DIR="$(cd -- "$(dirname -- "$SCRIPT_PATH")" && pwd -P)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf 'This installer is for macOS. Your files have not been changed.\n' >&2
  exit 1
fi

FAILED_STEPS=()

record_failure() {
  FAILED_STEPS[${#FAILED_STEPS[@]}]="$1"
  printf 'Failed: %s\n' "$1" >&2
}

run_step() {
  local description="$1"
  local status
  shift

  printf '\n==> %s\n' "$description"
  if "$@"; then
    printf 'Done: %s\n' "$description"
  else
    status=$?
    record_failure "$description (exit $status)"
  fi
}

install_homebrew() {
  local installer_script

  if ! installer_script="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; then
    printf 'Could not download the Homebrew installer.\n' >&2
    return 1
  fi

  /bin/bash -c "$installer_script"
}

if ! command -v brew >/dev/null 2>&1; then
  printf 'Homebrew is not installed. Installing it now...\n'
  run_step "Install Homebrew" install_homebrew
fi

if ! command -v brew >/dev/null 2>&1; then
  for brew_path in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -x "$brew_path" ]]; then
      if eval "$("$brew_path" shellenv)"; then
        break
      else
        status=$?
        record_failure "Configure Homebrew environment (exit $status)"
      fi
    fi
  done
fi

if command -v brew >/dev/null 2>&1; then
  while IFS= read -r entry || [[ -n "$entry" ]]; do
    [[ -z "$entry" || "$entry" == \#* ]] && continue

    if [[ "$entry" =~ ^(tap|brew|cask)[[:space:]]\"([^\"]+)\"$ ]]; then
      kind="${BASH_REMATCH[1]}"
      package="${BASH_REMATCH[2]}"
    else
      record_failure "Unrecognized Brewfile entry: $entry"
      continue
    fi

    case "$kind" in
      tap)
        run_step "Homebrew tap $package" brew tap "$package"
        ;;
      brew)
        run_step "Homebrew formula $package" brew install "$package"
        ;;
      cask)
        run_step "Homebrew cask $package" brew install --cask "$package"
        ;;
    esac
  done < "$DOTFILES_DIR/dotfiles/Brewfile"
else
  record_failure "Homebrew is unavailable; package installations were skipped"
fi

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

run_step "Configure Bash shell" add_shell_config "$HOME/.bashrc" ".bashrc"
run_step "Configure zsh shell" add_shell_config "$HOME/.zshrc" ".zshrc"

if [[ ! -f "$HOME/.bash_profile" ]] ||
  ! grep -Eq '(^|[[:space:]])(source|\.)[[:space:]].*\.bashrc' "$HOME/.bash_profile"; then
  run_step "Configure Bash login shell" add_shell_config "$HOME/.bash_profile" ".bashrc"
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
  run_step "Link VS Code settings" link_vscode_file "$DOTFILES_DIR/dotfiles/settings.json" "$vscode_user_dir/settings.json"
  run_step "Link VS Code keybindings" link_vscode_file "$DOTFILES_DIR/dotfiles/keybindings.json" "$vscode_user_dir/keybindings.json"
  run_step "Link Markdown snippets" link_vscode_file "$DOTFILES_DIR/dotfiles/snippets/markdown.json" "$vscode_user_dir/snippets/markdown.json"

  if [[ -f "$DOTFILES_DIR/dotfiles/extensions.txt" ]]; then
    while IFS= read -r extension || [[ -n "$extension" ]]; do
      [[ -z "$extension" || "$extension" == \#* ]] && continue
      run_step "VS Code extension $extension" code --install-extension "$extension"
    done < "$DOTFILES_DIR/dotfiles/extensions.txt"
  else
    record_failure "VS Code extension list is missing"
  fi
else
  printf 'The VS Code CLI (code) was not found; skipping VS Code setup.\n'
fi

if (( ${#FAILED_STEPS[@]} > 0 )); then
  printf '\nInstallation finished with %d failed step(s):\n' "${#FAILED_STEPS[@]}" >&2
  for failure in "${FAILED_STEPS[@]}"; do
    printf '  - %s\n' "$failure" >&2
  done
  exit 1
fi

printf '\nInstallation complete. Open a new terminal to load the shell configuration.\n'
