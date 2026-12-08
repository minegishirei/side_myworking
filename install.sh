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

OS_NAME="$(uname -s)"
case "$OS_NAME" in
  Darwin)
    PLATFORM="macos"
    ;;
  Linux)
    PLATFORM="linux"
    ;;
  *)
    printf 'This installer supports macOS and Linux. Your files have not been changed.\n' >&2
    exit 1
    ;;
esac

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

  if [[ "$PLATFORM" == "linux" ]]; then
    if [[ -z "${SUDO_ASKPASS:-}" ]] && command -v sudo >/dev/null 2>&1; then
      export SUDO_ASKPASS="${SUDO_ASKPASS:-}"
    fi
  fi

  if ! installer_script="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; then
    printf 'Could not download the Homebrew installer.\n' >&2
    return 1
  fi

  if [[ "$PLATFORM" == "macos" ]]; then
    /bin/bash -c "$installer_script"
  else
    /bin/bash -c "$installer_script"
  fi
}

if [[ "$PLATFORM" == "macos" ]]; then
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
else
  run_privileged() {
    if [[ "$(id -u)" == "0" ]]; then
      "$@"
    elif command -v sudo >/dev/null 2>&1; then
      sudo -A "$@"
    else
      printf 'sudo is required to install Linux packages.\n' >&2
      return 1
    fi
  }

  install_linux_packages() {
    local packages

    if command -v apt-get >/dev/null 2>&1; then
      run_privileged apt-get update &&
        packages=(git curl zsh bash-completion tmux tree jq ripgrep fd-find bat eza zoxide shellcheck shfmt starship fzf gh)
      [[ -n "${packages[*]:-}" ]] || return 1
      for package in "${packages[@]}"; do
        run_step "Linux package $package" run_privileged apt-get install -y "$package"
      done
    elif command -v dnf >/dev/null 2>&1; then
      packages=(git curl zsh bash-completion tmux tree jq ripgrep fd-find bat eza zoxide ShellCheck shfmt starship fzf gh)
      for package in "${packages[@]}"; do
        run_step "Linux package $package" run_privileged dnf install -y "$package"
      done
    elif command -v pacman >/dev/null 2>&1; then
      packages=(git curl zsh bash-completion tmux tree jq ripgrep fd eza zoxide shellcheck shfmt starship fzf github-cli)
      run_privileged pacman -Sy --needed --noconfirm "${packages[@]}" ||
        record_failure "Linux package installation"
    elif command -v apk >/dev/null 2>&1; then
      packages=(git curl zsh bash-completion tmux tree jq ripgrep fd bat eza zoxide shellcheck shfmt starship fzf github-cli)
      run_privileged apk add "${packages[@]}" ||
        record_failure "Linux package installation"
    else
      record_failure "Unsupported Linux package manager"
    fi
  }

  run_step "Install Linux packages" install_linux_packages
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

merge_vscode_file() {
  local source_file="$1"
  local target_file="$2"
  local backup_file
  local python_bin

  if command -v python3 >/dev/null 2>&1; then
    python_bin="$(command -v python3)"
  elif [[ -x /usr/bin/python3 ]]; then
    python_bin="/usr/bin/python3"
  else
    record_failure "Python 3 is required to merge VS Code settings"
    return 1
  fi

  mkdir -p "$(dirname "$target_file")"

  if [[ -e "$target_file" || -L "$target_file" ]]; then
    local resolved_target=""
    if [[ -L "$target_file" ]]; then
      resolved_target="$(readlink "$target_file" 2>/dev/null || true)"
      if [[ -n "$resolved_target" && "$resolved_target" != /* ]]; then
        resolved_target="$(dirname "$target_file")/$resolved_target"
      fi
      if [[ -n "$resolved_target" && -f "$resolved_target" ]]; then
        cp -p "$resolved_target" "$target_file.resolved.$$"
      fi
    fi
    backup_file="$target_file.backup.$(date '+%Y%m%d-%H%M%S')"
    if ! mv "$target_file" "$backup_file"; then
      record_failure "Backup VS Code file $target_file"
      return 1
    fi
    if [[ -f "$target_file.resolved.$$" ]]; then
      mv "$target_file.resolved.$$" "$target_file"
    fi
    printf 'Preserved the previous file at %s.\n' "$backup_file"
  fi

  if "$python_bin" - "$source_file" "$target_file" <<'PY'
import json
import sys
from pathlib import Path

source_path = Path(sys.argv[1])
target_path = Path(sys.argv[2])

def strip_jsonc(text):
    result = []
    in_string = False
    escape = False
    line_comment = False
    block_comment = False
    index = 0
    while index < len(text):
        char = text[index]
        following = text[index:index + 2]
        if line_comment:
            if char == "\n":
                line_comment = False
                result.append(char)
            index += 1
            continue
        if block_comment:
            if following == "*/":
                block_comment = False
                index += 2
            else:
                if char == "\n":
                    result.append(char)
                index += 1
            continue
        if in_string:
            result.append(char)
            if escape:
                escape = False
            elif char == "\\":
                escape = True
            elif char == '"':
                in_string = False
            index += 1
            continue
        if following == "//":
            line_comment = True
            index += 2
            continue
        if following == "/*":
            block_comment = True
            index += 2
            continue
        if char == '"':
            in_string = True
        result.append(char)
        index += 1

    cleaned = "".join(result)
    output = []
    in_string = False
    escape = False
    index = 0
    while index < len(cleaned):
        char = cleaned[index]
        if in_string:
            output.append(char)
            if escape:
                escape = False
            elif char == "\\":
                escape = True
            elif char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            output.append(char)
            index += 1
            continue
        if char == ",":
            next_index = index + 1
            while next_index < len(cleaned) and cleaned[next_index].isspace():
                next_index += 1
            if next_index < len(cleaned) and cleaned[next_index] in "}]":
                index += 1
                continue
        output.append(char)
        index += 1
    return "".join(output)

def load_jsonc(path):
    return json.loads(strip_jsonc(path.read_text(encoding="utf-8")))

source = load_jsonc(source_path)
if not target_path.exists():
    target_path.write_text(source_path.read_text(encoding="utf-8"), encoding="utf-8")
else:
    existing_text = target_path.read_text(encoding="utf-8")
    existing = json.loads(strip_jsonc(existing_text))
    if target_path.name == "settings.json":
        if not isinstance(existing, dict) or not isinstance(source, dict):
            raise ValueError("settings.json must contain a JSON object")
        missing = {key: value for key, value in source.items() if key not in existing}
        if missing:
            stripped = existing_text.rstrip()
            closing = stripped.rfind("}")
            if closing < 0:
                raise ValueError("Could not find the settings object closing brace")
            prefix = stripped[:closing].rstrip()
            separator = "" if prefix.strip() == "{" or prefix.rstrip().endswith(",") else ","
            entries = []
            for key, value in missing.items():
                entries.append(
                    "  " + json.dumps(key, ensure_ascii=False) +
                    ": " + json.dumps(value, ensure_ascii=False, indent=2).replace("\n", "\n  ")
                )
            merged = prefix + separator + "\n" + ",\n".join(entries) + "\n" + stripped[closing:]
        else:
            merged = existing_text
    else:
        if not isinstance(existing, list) or not isinstance(source, list):
            raise ValueError("keybindings.json must contain a JSON array")
        combined = list(existing)
        for entry in source:
            if entry not in combined:
                combined.append(entry)
        merged = json.dumps(combined, ensure_ascii=False, indent=2) + "\n"
    target_path.write_text(merged, encoding="utf-8")
PY
  then
    printf 'Merged %s.\n' "$target_file"
    return
  else
    status=$?
    if [[ -n "${backup_file:-}" && ( -e "$backup_file" || -L "$backup_file" ) ]]; then
      mv "$backup_file" "$target_file"
    fi
    printf 'Could not merge %s; the previous file was restored if one existed.\n' "$target_file" >&2
    return "$status"
  fi
}

if command -v code >/dev/null 2>&1; then
  if [[ "$PLATFORM" == "macos" ]]; then
    vscode_user_dir="$HOME/Library/Application Support/Code/User"
  else
    vscode_user_dir="$HOME/.config/Code/User"
    for candidate in \
      "$HOME/.config/Code/User" \
      "$HOME/.config/Code - OSS/User" \
      "$HOME/.config/VSCodium/User" \
      "$HOME/.var/app/com.visualstudio.code/config/Code/User"; do
      if [[ -d "$candidate" ]] || [[ -e "$candidate/settings.json" ]]; then
        vscode_user_dir="$candidate"
        break
      fi
    done
  fi
  run_step "Merge VS Code settings" merge_vscode_file "$DOTFILES_DIR/dotfiles/settings.json" "$vscode_user_dir/settings.json"
  run_step "Merge VS Code keybindings" merge_vscode_file "$DOTFILES_DIR/dotfiles/keybindings.json" "$vscode_user_dir/keybindings.json"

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
