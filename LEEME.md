# Busca AirPods

App para iPhone que hace sonar un pitido largo y fuerte por los AirPods conectados, para encontrarlos. Incluye un radar Bluetooth experimental y un atajo a la app Buscar.

Apple no permite que una app lance el «Reproducir sonido» de Buscar. Esta app reproduce un tono por la salida de audio, así que **solo suena si los AirPods están conectados** (fuera del estuche y cerca del iPhone).

Requiere iPhone con iOS 16 o superior.

## Qué hay que hacer (en orden)

| # | Quién | Qué |
|---|---|---|
| 1 | ChatGPT | Pegarle `PROMPT_PARA_CHATGPT.txt` adjuntando el zip. Sube el proyecto a GitHub. |
| 2 | GitHub (automático) | Pestaña **Actions** → «Build IPA» en verde (unos 5-10 min). |
| 3 | Tú | **Releases** → «BuscaAirPods (última versión)» → descargar `BuscaAirPods.ipa`. |
| 4 | Tú (PC) | Instalar **Sideloadly** (sideloadly.io). En Windows necesita iTunes e iCloud de apple.com, no los de Microsoft Store. |
| 5 | Tú | Cable USB → abrir Sideloadly → arrastrar el `.ipa` → escribir tu Apple ID → *Start*. La contraseña la escribes tú en Sideloadly. |
| 6 | Tú (iPhone) | Ajustes → Privacidad y seguridad → **Modo desarrollador** → activar y reiniciar. |
| 7 | Tú (iPhone) | Ajustes → General → VPN y gestión de dispositivos → **confiar** en tu Apple ID. |

Con un Apple ID gratuito la app caduca a los 7 días. Hay que repetir los pasos 4-5 con el mismo `.ipa` y se renueva.

## Uso

1. Saca los AirPods del estuche. Ajustes → Bluetooth → (i) de los AirPods → desactiva **Detección automática de oído**.
2. Abre la app y comprueba que «Salida de audio» muestra tus AirPods.
3. **Hacer sonar**: sube el volumen en 3 s hasta el máximo. Elige la duración arriba.

## Si falla la compilación en GitHub

Que ChatGPT lea el log de error y lo corrija, o pásale el mensaje a Claude.
Si el problema es el radar, se puede borrar `BuscaAirPods/Radar.swift` y las 2 líneas de «Radar» en `ContentView.swift`.
