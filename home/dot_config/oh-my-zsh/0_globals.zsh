KERNEL_NAME="$(uname -s)"
MACHINE_NAME="$(uname -m)"

function is_cygwin() {
  [[ "${KERNEL_NAME}" = CYGWIN* ]]
}

function is_mac() {
  [[ "${KERNEL_NAME}" = Darwin ]]
}

if grep microsoft /proc/sys/kernel/osrelease &>/dev/null; then
  IS_WSL=true
else
  IS_WSL=false
fi

function has_cmd() {
  command -v "$1" >/dev/null
  return 0
}

function is_raspberry_pi_os_64() {
  grep "Raspberry Pi" /proc/device-tree/model &>/dev/null && [ "aarch64" = "${MACHINE_NAME}" ]
}
function is_intellij_terminal() {
  compgen -v | grep -e "^_INTELLIJ_.*" >/dev/null && [ $SHLVL = "1" ]
}


export EDITOR=vim
export DEFAULT_PROXY="127.0.0.1:7892"

bindkey '\e.' insert-last-word
bindkey '≥' insert-last-word
if has_cmd dircolors; then
  eval $(dircolors ~/.dircolors.256dark)
  zstyle ':completion:*:default' list-colors "${(s.:.)LS_COLORS}"
  alias ls='ls --color=auto'
fi

# 补全列表：行优先（左→右、上→下），Tab 直接进菜单，继续输入即重新过滤
setopt AUTO_LIST LIST_ROWS_FIRST MENU_COMPLETE
zstyle ':completion:*' menu select interactive

#Terraform
TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache"
[ -d "${TF_PLUGIN_CACHE_DIR}" ] || mkdir -p "${TF_PLUGIN_CACHE_DIR}"
if is_cygwin; then
  TF_PLUGIN_CACHE_DIR="$(cygpath -m "${TF_PLUGIN_CACHE_DIR}")"
fi
export TF_PLUGIN_CACHE_DIR

#Golang
GOPATH="$HOME/go"
GOBIN="${GOPATH}/bin"
if is_cygwin; then
  #Under cygwin, golang don't recognize unix path style
  GOPATH=$(cygpath -m "${GOPATH}")
  GOBIN=$(cygpath -m "${GOBIN}")
  #Cygwin need the unix path
  PATH="$(cygpath -u "${GOBIN}"):$PATH"
else
  PATH="${GOBIN}:$PATH"
fi
export GOPATH GOBIN

if is_cygwin; then
  export MAVEN_OPTS="-Duser.language=en -Duser.home=$(cygpath -w "$HOME") -Dfile.encoding=UTF-8"
  export JAVA_HOME="D:/jdks/jdk-11.0.8"
  export DOCKER_HOST="127.0.0.1:7070"

  function enable_msvc() {
    VCBUILD_PATH=$(cygpath -u 'D:\Microsoft Visual Studio\2019\BuildTools\VC\Auxiliary\Build')
    if [ -d "${VCBUILD_PATH}" ]; then
    query_vcvarsall() {
      local envvar=$1
      (cd "${VCBUILD_PATH}" &&
       cmd /c "VcVarsAll.bat amd64 >nul && d:/cygwin/bin/bash -c 'printenv ${envvar}'")
    }
      export PATH="$(query_vcvarsall PATH):$PATH"
      export INCLUDE="$(query_vcvarsall INCLUDE)"
      export LIB="$(query_vcvarsall LIB)"
    fi
  }

fi

if has_cmd eza; then
  alias ls='eza --icons -F -H --group-directories-first'
fi

### nnn settings
export NNN_PLUG='f:finder;o:fzopen;p:mocq;d:diffs;t:nmount;v:imgview'
export NNN_FCOLORS=c1e2272e006033f7c6d6abc4
export NNN_COLORS=1234
export NNN_OPTS="cdEnrx"

### user's private bin
export PATH=$HOME/.local/bin:$PATH
### asdf → mise（2026-12-02 迁移，asdf 的 shims 注入已移除）
# 镜像 clone（~/workspace/dotfiles）是 dotfiles 仓库的完整检出，里面有
# .config/mise/config.toml 的副本；mise 会把它当项目配置读取，未信任时直接报错退出。
# 用环境变量预信任：写进配置文件本身会被复制进 clone，反而触发「非全局配置」告警。
export MISE_TRUSTED_CONFIG_PATHS="$HOME/workspace/dotfiles"
### Krew – kubectl plugin manager
export PATH="${KREW_ROOT:-$HOME/.krew}/bin:$PATH"
export PATH="${HOME}/.openclaw/bin:$PATH"

#WSL 自动启动 Tmux 脚本（防止在 Tmux 内部或 SSH 连接时重复触发）
#if [ -z "$TMUX" ] && [ -z "$SSH_CONNECTION" ] && command -v tmux >/dev/null 2>&1; then
#    tmux attach-session -t default 2>/dev/null || tmux new-session -s default
#fi

# 1. 核心 X11 输入法配置
export XMODIFIERS="@im=fcitx"
export GTK_IM_MODULE="fcitx"
export QT_IM_MODULE="fcitx"
export IM_MODULE="fcitx"

# 2. 检查 fcitx5 是否已经在运行，如果没有，则自动在后台启动并屏蔽 Wayland
if ! pgrep -x "fcitx5" > /dev/null; then
    fcitx5 --disable=wayland,waylandim -d > /dev/null 2>&1
fi

# 3. 让nodejs使用Linux的证书链
export NODE_OPTIONS="--use-openssl-ca"
# 4. 让Firefox不使用WSL的Wayland
export MOZ_ENABLE_WAYLAND=0
# 5. iCode 在 zellij 里启动时把 Tab 名改成它的工作目录（含 tools/icode.zsh 里的 icode() 包装）
[ -f ~/.config/zellij/tools/icode.zsh ] && source ~/.config/zellij/tools/icode.zsh
