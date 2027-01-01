#!/usr/bin/env bash
# Genera los iconos de la app a partir del isotipo (assets/icon/isotipo.png):
# PNG de fondo transparente con la marca sola, sin el texto. El logo completo no
# sirve: es apaisado y en un icono se ve diminuto o queda cortado por la máscara.
#
# Produce:
#   assets/icon/logo_app.png          icono base (marca sobre blanco, sin alfa)
#   assets/icon/logo_adaptativo.png   capa frontal del icono adaptativo Android
#   android/.../drawable-*/ic_notification.png  icono de la barra de estado
#
# Uso:  ./herramientas/generar_iconos.sh   (requiere ImageMagick)
#       después:  dart run flutter_launcher_icons
set -euo pipefail

cd "$(dirname "$0")/.."
ORIGEN="assets/icon/isotipo.png"
RES="android/app/src/main/res"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

command -v magick >/dev/null || { echo "Falta ImageMagick (magick)"; exit 1; }
[ -f "$ORIGEN" ] || { echo "No existe $ORIGEN"; exit 1; }

# 1. Quitar el margen transparente.
magick "$ORIGEN" -trim +repage "PNG32:$TMP/isotipo.png"

# 2. La silueta es el canal alfa. Hace falta para las dos cosas: el frente
#    adaptativo necesita fondo transparente (el color lo pone la capa de atrás),
#    y el icono de notificación se dibuja SOLO con el alfa — Android ignora el
#    color y por eso un PNG opaco sale como un cuadrado blanco.
magick "$TMP/isotipo.png" -channel RGB -evaluate set 0 +channel "PNG32:$TMP/negro.png"
magick "$TMP/isotipo.png" -channel RGB -evaluate set 100% +channel "PNG32:$TMP/blanco.png"

# 3. Iconos de la app. Tamaño de la marca en el frente adaptativo: hay que
#    contar dos reducciones encadenadas. flutter_launcher_icons mete la capa en
#    un inset del 16% (se queda en el 68%), y encima Android solo enseña el 66%
#    central al aplicar su máscara. Con 700/1024 la marca acaba ocupando ~46%
#    del icono, que llena bien el círculo sin que la máscara le coma nada
#    (su diagonal, 54%, cabe en el 66% visible). Bajarlo la deja "lejos".
#    Los PNG salen como RGBA (PNG32) a propósito: en escala de grises con alfa
#    flutter_launcher_icons los procesa mal y escribe un foreground vacío, sin
#    dar ningún error — el icono queda como un cuadro liso.
magick "$TMP/negro.png" -resize x700 -background none -gravity center \
  -extent 1024x1024 PNG32:assets/icon/logo_adaptativo.png
magick "$TMP/negro.png" -resize x740 -background white -gravity center \
  -extent 1024x1024 -alpha remove -alpha off PNG24:assets/icon/logo_app.png

# 4. Icono de la barra de estado, en las densidades que pide Android.
for par in mdpi:24 hdpi:36 xhdpi:48 xxhdpi:72 xxxhdpi:96; do
  dens="${par%%:*}"; px="${par##*:}"
  mkdir -p "$RES/drawable-$dens"
  magick "$TMP/blanco.png" -resize "x$((px * 88 / 100))" -background none \
    -gravity center -extent "${px}x${px}" \
    "PNG32:$RES/drawable-$dens/ic_notification.png"
done

echo "Iconos generados. Ahora ejecuta: dart run flutter_launcher_icons"
