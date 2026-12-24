#!/bin/bash
# Yol Gösteren İmleç, Mac kurulumu. Uygulamayı indirir, Uygulamalar klasörüne koyar, açar.
set -e
KAYNAK="${IMLEC_KAYNAK:-https://raw.githubusercontent.com/GrafikBurak/yol-gosteren-imlec/main/mac}"
YER="${IMLEC_YER:-$HOME/Applications}"
AD="Yol Gösteren İmleç.app"
if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then echo "macOS 14 ya da üstü gerekiyor."; exit 1; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
echo "İndiriliyor..."
curl -fsSL "$KAYNAK/YolGosterenImlec.zip" -o "$T/u.zip"
ditto -x -k "$T/u.zip" "$T/ac"
codesign --verify --strict "$T/ac/$AD"
mkdir -p "$YER"
[ -n "$IMLEC_ACMA" ] || pkill -x YolGosterenImlec 2>/dev/null || true
rm -rf "$YER/$AD"
ditto "$T/ac/$AD" "$YER/$AD"
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ] && [ ! -x /opt/homebrew/bin/claude ] && [ ! -x /usr/local/bin/claude ] && [ ! -x "$HOME/.claude/local/claude" ] && [ ! -d "$HOME/Library/Application Support/Claude/claude-code" ]; then
  echo "Claude Code bulunamadı. Önce onu kur ve giriş yap: https://claude.com/claude-code"
fi
[ -n "$IMLEC_ACMA" ] || open "$YER/$AD"
echo "Kuruldu. Açılan pencerede eksik görünenleri tamamla, sonra Control + Option + G'ye bas ve sor. Kapatmak için Esc."
