#!/bin/bash
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# ── Resynchronise le dépôt sur le dernier origin/main ───────────────────────
# Le conteneur distant est éphémère : à chaque reprise il repart d'un snapshot
# figé au commit de départ, PAS du HEAD distant courant. Sans resync, HEAD est
# périmé et committer par-dessus créerait une divergence. C'est sûr ici : le
# conteneur est jetable et tout le travail validé est poussé sur origin. On
# n'écrase JAMAIS de modifications locales non commitées (garde `status`).
if [ -d "$CLAUDE_PROJECT_DIR/.git" ]; then
  BR="main"
  if git -C "$CLAUDE_PROJECT_DIR" fetch origin "$BR" --quiet 2>/dev/null; then
    if [ -z "$(git -C "$CLAUDE_PROJECT_DIR" status --porcelain)" ]; then
      git -C "$CLAUDE_PROJECT_DIR" checkout -q "$BR" 2>/dev/null || true
      if git -C "$CLAUDE_PROJECT_DIR" reset --hard "origin/$BR" --quiet 2>/dev/null; then
        echo "Resynchronisé sur origin/$BR ($(git -C "$CLAUDE_PROJECT_DIR" rev-parse --short HEAD))"
      fi
    else
      echo "⚠ Modifications locales non commitées — resync ignorée (aucun écrasement)."
    fi
  else
    echo "⚠ git fetch impossible (réseau) — HEAD peut être périmé, resynchroniser manuellement."
  fi
fi

# ── Hooks git et identité : tests avant chaque commit, auteur, message, branche ──
# Les hooks vivent dans .git/hooks, qui n'est pas versionné et disparaît donc à
# chaque conteneur neuf. Les nôtres sont dans tools/git-hooks/ (versionnés) et
# branchés ici par core.hooksPath — la règle « run.sh avant chaque commit » est
# ainsi tenue par git, pas par la mémoire.
if [ -d "$CLAUDE_PROJECT_DIR/tools/git-hooks" ]; then
  chmod +x "$CLAUDE_PROJECT_DIR"/tools/git-hooks/* 2>/dev/null || true
  # L'outillage règle git au nom de Claude : les commits portent celui du propriétaire du dépôt.
  git -C "$CLAUDE_PROJECT_DIR" config user.name "$(git -C "$CLAUDE_PROJECT_DIR" log -1 --author=Ludowik --format=%an)"
  git -C "$CLAUDE_PROJECT_DIR" config user.email "$(git -C "$CLAUDE_PROJECT_DIR" log -1 --author=Ludowik --format=%ae)"
  git -C "$CLAUDE_PROJECT_DIR" config core.hooksPath tools/git-hooks 2>/dev/null \
    && echo "hooks git actifs (pre-commit : auteur et tests ; commit-msg : message ; pre-push : main seulement)"
fi

# ── Dépendances système (la plupart sont déjà dans l'image) ──────────────────
if [ "$(uname)" = "Linux" ]; then
  sudo apt-get update -y -qq --ignore-missing 2>/dev/null || true
  sudo apt-get install -y -qq --no-install-recommends \
    build-essential cmake git \
    libasound2-dev libx11-dev libxrandr-dev libxi-dev \
    libxcursor-dev libxinerama-dev libgl1-mesa-dev 2>/dev/null || true

  # ── Lua, référence du tableau de benchmarks (bench/bench_all.sh) ───────────
  # Python est déjà dans l'image ; Lua non, et sans lui le benchmark perd son point de
  # comparaison. Une seule ligne : la distribution ne propose qu'un Lua à la fois, donc
  # rien à départager. NE PAS compiler Lua depuis les sources (lua.org est bloqué par le
  # proxy). Le jour où Ubuntu avance, corriger ce nom de paquet.
  sudo apt-get install -y -qq --no-install-recommends lua5.4 2>/dev/null || true
  command -v lua5.4 >/dev/null 2>&1 \
    && echo "benchmarks : lua5.4 présent" \
    || echo "⚠ benchmarks : lua5.4 absent — la colonne de référence sera N/A"

  # ── LuaJIT et Java, deux colonnes de plus du même tableau ──────────────────
  # LuaJIT rejoue les MÊMES fichiers bench/*.lua (pas de bench_*.luajit distinct) ; Java
  # tourne déjà dans l'image pour d'autres besoins, mais rien ne le garantit, donc la même
  # ligne défensive que pour lua5.4.
  sudo apt-get install -y -qq --no-install-recommends luajit default-jdk-headless 2>/dev/null || true
  command -v luajit >/dev/null 2>&1 \
    && echo "benchmarks : luajit présent" \
    || echo "⚠ benchmarks : luajit absent — la colonne LuaJIT sera N/A"
  command -v java >/dev/null 2>&1 \
    && echo "benchmarks : java présent" \
    || echo "⚠ benchmarks : java absent — la colonne Java sera N/A"

  # ── Compilateurs récents, pour comparer la VM d'un compilateur à l'autre ───
  # Clang 20 est dans Ubuntu ; GCC 15 vient du PPA « toolchain-r », dont la clé est tirée du
  # serveur de clés Ubuntu (empreinte complète, jamais `trusted=yes`). Le build par défaut
  # garde le compilateur du système : ceux-ci ne servent qu'aux mesures (CXX=g++-15 / clang++-20).
  command -v clang++-20 >/dev/null 2>&1 \
    || sudo apt-get install -y -qq --no-install-recommends clang-20 2>/dev/null || true
  if ! command -v g++-15 >/dev/null 2>&1; then
    TC_KEY=/usr/share/keyrings/toolchain-r.gpg
    curl -fsS --max-time 20 "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0xC8EC952E2A0E1FBDC5090F6A2C277A0A352154E5" \
      | gpg --dearmor 2>/dev/null | sudo tee "$TC_KEY" >/dev/null || true
    echo "deb [signed-by=$TC_KEY] https://ppa.launchpadcontent.net/ubuntu-toolchain-r/test/ubuntu noble main" \
      | sudo tee /etc/apt/sources.list.d/toolchain-r.list >/dev/null
    sudo apt-get update -qq -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/toolchain-r.list \
      -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0 2>/dev/null || true
    sudo apt-get install -y -qq --no-install-recommends g++-15 2>/dev/null || true
  fi
  for c in clang++-20 g++-15; do
    command -v $c >/dev/null 2>&1 && echo "compilateur : $c présent" || echo "⚠ compilateur : $c absent"
  done

  # ── SDK Emscripten (cible WASM) ────────────────────────────────────────────
  EMSDK_DIR="$HOME/emsdk"
  if [ ! -d "$EMSDK_DIR" ]; then
    git clone https://github.com/emscripten-core/emsdk.git "$EMSDK_DIR"
  fi
  "$EMSDK_DIR/emsdk" install latest
  "$EMSDK_DIR/emsdk" activate latest
  # shellcheck disable=SC1091
  source "$EMSDK_DIR/emsdk_env.sh"
  grep -qxF "source $EMSDK_DIR/emsdk_env.sh" ~/.bashrc \
    || echo "source $EMSDK_DIR/emsdk_env.sh" >> ~/.bashrc

  # ── Playwright + chromium (tests web/WASM) ─────────────────────────────────
  # `--with-deps` échoue ici (le proxy refuse les PPA) : le paquet npm et le
  # navigateur, eux, s'installent. Ne pas conclure que Playwright est absent.
  if ! command -v node &>/dev/null; then
    sudo apt-get install -y -qq --no-install-recommends nodejs npm 2>/dev/null || true
  fi
  npm install -g @playwright/test 2>/dev/null || true
  npx playwright install --with-deps chromium 2>/dev/null || true
fi

# ── Configuration + build natif (raylib via FetchContent) ───────────────────
cmake -S "$CLAUDE_PROJECT_DIR" -B "$CLAUDE_PROJECT_DIR/build" \
      -DCMAKE_BUILD_TYPE=Release -Wno-dev --log-level=WARNING
cmake --build "$CLAUDE_PROJECT_DIR/build" -j"$(nproc)"

# ── Chaînes de test graphique (mémo — voir CLAUDE.md « Tests graphiques ») ───
# DEUX moyens FONCTIONNENT ici ; ne jamais conclure « environnement cassé » :
#  A. Desktop raylib sous Xvfb : `bash tools/run-headless.sh <script.ol>`
#     (build-gfx/ollin ; capture via gfx.screenshot("f.png") CHEMIN RELATIF,
#      quitter avec gfx.quit() après la capture).
#  B. Playwright/chromium (/opt/pw-browsers/.../chrome) : file://PNG ou playground
#     servi en local — inspection pixels par drawImage+getImageData.
# build-gfx/ est gitignoré (perdu à chaque reprise du conteneur) → on le
# reconstruit pour que la chaîne A soit prête. Lancé en TÂCHE DE FOND détachée
# (nohup) pour ne pas rallonger le démarrage : la compilation (~1 min) se fait
# pendant le travail. Marqueur `build-gfx/.ready` écrit à la fin (source raylib
# réutilisée du build WASM ci-dessus). Voir CLAUDE.md : avant un test xvfb,
# vérifier build-gfx/ollin ; sinon lancer `bash tools/native-gfx.sh` (fallback).
nohup bash -c 'bash "'"$CLAUDE_PROJECT_DIR"'/tools/native-gfx.sh" >/tmp/native-gfx.log 2>&1 \
  && touch "'"$CLAUDE_PROJECT_DIR"'/build-gfx/.ready"' >/dev/null 2>&1 &
disown 2>/dev/null || true
echo "build-gfx : compilation raylib desktop en tâche de fond (tests xvfb) — log /tmp/native-gfx.log"
