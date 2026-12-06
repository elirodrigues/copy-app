#!/bin/bash
# Teste de ponta a ponta no app real, usando uma pasta temporária (nada é gravado nas preferências).
set -euo pipefail
cd "$(dirname "$0")/.."

TOTAL=8
FAILED=0
WORK="$(mktemp -d)"
SHOTS="$WORK/shots"
HELPER="$WORK/helper"
PID=""
mkdir -p "$SHOTS"
cleanup() {
    [[ -n "$PID" ]] && kill "$PID" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

step() { printf '[%s/%s · %3s%%] %s\n' "$1" "$TOTAL" "$(($1 * 100 / TOTAL))" "$2"; }
ok() { echo "      ✅ $1"; }
fail() { echo "      ❌ $1"; FAILED=$((FAILED + 1)); }
check() { if [[ "$1" == "$2" ]]; then ok "$3"; else fail "$3 (esperado '$2', veio '$1')"; fi; }
panel() { "$HELPER" panel "$PID"; }
wait_panel() { for _ in $(seq 1 30); do [[ "$(panel)" != none ]] && return 0; sleep 0.1; done; return 1; }
stays_hidden() { for _ in $(seq 1 15); do [[ "$(panel)" == none ]] || return 1; sleep 0.2; done; }

if pgrep -x CopyShot >/dev/null; then
    echo "Encerre o CopyShot em execução antes do teste."
    exit 1
fi

step 1 "Gerando o app e o ajudante de teste"
./scripts/build-app.sh >"$WORK/build.log" 2>&1 || { cat "$WORK/build.log"; exit 1; }
swiftc -O scripts/e2e-helper.swift -o "$HELPER"
ok "compilado"

step 2 "Abrindo o app (sem ícone no Dock)"
"$HELPER" shot "$SHOTS/antigo.png" flagged
open -n dist/CopyShot.app --args -watchedFolderPath "$SHOTS" -monitoringPaused NO
for _ in $(seq 1 50); do PID="$(pgrep -x CopyShot || true)"; [[ -n "$PID" ]] && break; sleep 0.1; done
sleep 1.5
check "$("$HELPER" policy "$PID")" accessory "app de barra de menus, fora do Dock"
check "$(panel)" none "screenshot que já existia não gera janela"

step 3 "Ignorando arquivos que não são screenshots"
"$HELPER" shot "$SHOTS/foto.png" plain
echo texto >"$SHOTS/nota.txt"
if stays_hidden; then ok "imagem comum e texto ignorados"; else fail "janela apareceu para arquivo comum"; fi

step 4 "Novo screenshot abre a janela sem roubar o foco"
FRONT="$("$HELPER" front)"
"$HELPER" shot "$SHOTS/novo.png" flagged
if wait_panel; then ok "janela apareceu: $(panel) (x y largura altura)"; else fail "janela não apareceu"; fi
check "$("$HELPER" corner "$PID")" "16 16" "canto inferior direito, 16 pt de margem"
check "$("$HELPER" front)" "$FRONT" "app em primeiro plano continua o mesmo"

step 5 "Fechamento automático após 10 s"
for _ in $(seq 1 100); do [[ "$(panel)" == none ]] && break; sleep 0.2; done
read -r SHOWN VISIBLE <<<"$("$HELPER" lifetime "$PID" "$SHOTS/cronometro.png")"
if [[ "$SHOWN" != none && $VISIBLE -ge 9500 && $VISIBLE -le 11000 ]]; then
    ok "apareceu em ${SHOWN} ms e fechou sozinha após ${VISIBLE} ms"
else
    fail "tempo fora do esperado: ${SHOWN} / ${VISIBLE:-?} ms (o ponteiro está sobre a janela?)"
fi

step 6 "Sem duplicatas ao renomear, copiar ou regravar"
mv "$SHOTS/novo.png" "$SHOTS/renomeado.png"
cp -p "$SHOTS/renomeado.png" "$SHOTS/copia.png"
touch "$SHOTS/renomeado.png"
if stays_hidden; then ok "nenhuma janela repetida"; else fail "notificação duplicada"; fi

step 7 "Nome nativo sem atributo e originais preservados"
"$HELPER" shot "$SHOTS/Captura de Tela $(date '+%Y-%m-%d') às $(date '+%H.%M.%S').png" plain
if wait_panel; then ok "reconhecido pelo nome padrão do macOS"; else fail "nome padrão não reconhecido"; fi
check "$(find "$SHOTS" -type f | wc -l | tr -d ' ')" 7 "todos os arquivos continuam na pasta"

step 8 "Captura nativa e consumo de recursos"
sleep 11
if [[ "$("$HELPER" capture-access)" == true ]]; then
    # Região mínima (40x40) com a ferramenta do próprio macOS; quem precisa de permissão é o terminal.
    screencapture -x -R0,0,40,40 "$SHOTS/nativo.png"
    if wait_panel; then ok "screenshot real do screencapture detectado"; else fail "screenshot real não detectado"; fi
    sleep 11
else
    echo "      ⏭  screencapture pulado: este terminal não tem permissão de Gravação de Tela"
fi
MEMORY="$(footprint -p "$PID" 2>/dev/null | sed -n 's/.*Footprint: *\([0-9.]* [KMG]B\).*/\1/p' | head -1 || true)"
echo "      memória (footprint): ${MEMORY:-?} · residente: $(($(ps -o rss= -p "$PID") / 1024)) MB · CPU ociosa: $(ps -o %cpu= -p "$PID" | tr -d ' ')%"

echo
if [[ $FAILED -eq 0 ]]; then echo "[100%] Todos os fluxos passaram."; else echo "[100%] $FAILED verificação(ões) falharam."; exit 1; fi
