#!/bin/bash
# Cropsyfarm: Hof mit Freunden teilen – ohne Konto, ohne Kosten.
# Startet die Web-Version von Cropsyfarm und zwei kostenlose Cloudflare-Tunnel (einen für die
# Webseite, einen für das Spiel) und zeigt dir den Link, den du deiner Freundin schickst.
cd "$(dirname "$0")"
WEB_PORT=8911
GAME_PORT=8910
BIN="$HOME/.cropsyfarm/cloudflared"
LOG="$(mktemp -d)"

echo "=== Cropsyfarm: Hof teilen ==="
echo
echo "1) Öffne Cropsyfarm.app, drücke Esc, dann »Mehrspieler« → »Meinen Hof hosten«."
echo "   (Dein Spielstand läuft dort weiter, du spielst ganz normal.)"
read -r -p "   Hast du das gemacht? Dann Enter drücken … " _

read -r -p "2) Wie soll deine Freundin im Spiel heißen? (Enter = Freundin) " NAME
NAME=${NAME:-Freundin}

if [ ! -x "$BIN" ]; then
  echo "Lade das kostenlose Tunnel-Programm (cloudflared) herunter …"
  mkdir -p "$HOME/.cropsyfarm"
  case "$(uname -m)" in
    arm64) F=cloudflared-darwin-arm64.tgz ;;
    *)     F=cloudflared-darwin-amd64.tgz ;;
  esac
  curl -fsSL -o "$LOG/cf.tgz" "https://github.com/cloudflare/cloudflared/releases/latest/download/$F" || { echo "Download fehlgeschlagen."; exit 1; }
  tar -xzf "$LOG/cf.tgz" -C "$HOME/.cropsyfarm" && chmod +x "$BIN"
fi

cleanup() { kill $PIDS 2>/dev/null; echo; echo "Beendet. Der Link ist jetzt ungültig."; }
PIDS=""
trap cleanup EXIT INT TERM

# Webseite (die Browser-Version) lokal bereitstellen
if command -v python3 >/dev/null 2>&1; then
  (cd web && python3 -m http.server "$WEB_PORT" >/dev/null 2>&1) & PIDS="$PIDS $!"
else
  (cd web && ruby -run -e httpd . -p "$WEB_PORT" >/dev/null 2>&1) & PIDS="$PIDS $!"
fi

"$BIN" tunnel --url "http://localhost:$WEB_PORT" --no-autoupdate >"$LOG/web.log" 2>&1 & PIDS="$PIDS $!"
"$BIN" tunnel --url "http://localhost:$GAME_PORT" --no-autoupdate >"$LOG/game.log" 2>&1 & PIDS="$PIDS $!"

echo "Starte Tunnel …"
WEB=""; GAME=""
for i in $(seq 1 60); do
  WEB=$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$LOG/web.log" | head -1)
  GAME=$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$LOG/game.log" | head -1)
  [ -n "$WEB" ] && [ -n "$GAME" ] && break
  sleep 1
done
if [ -z "$WEB" ] || [ -z "$GAME" ]; then
  echo "Tunnel konnte nicht gestartet werden. Log: $LOG"; exit 1
fi

LINK="$WEB/?host=wss://${GAME#https://}&name=$NAME"
echo
echo "=============================================================="
echo " Schick deiner Freundin diesen Link (Chrome, Firefox oder Safari):"
echo
echo "   $LINK"
echo
echo "=============================================================="
echo " Der Link gilt, solange dieses Fenster offen ist und Cropsyfarm"
echo " das Hosten läuft. Beim ersten Öffnen lädt die Seite ca. 40 MB."
echo " Fenster schließen oder Strg+C beendet das Teilen."
printf '%s' "$LINK" | pbcopy 2>/dev/null && echo " (Der Link ist schon in deiner Zwischenablage.)"
wait
