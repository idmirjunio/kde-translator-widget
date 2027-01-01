# KDE Translator Widget

## Features:

- AI translation via OpenAI, Gemini, Claude, Groq, Mistral, DeepSeek, OpenRouter,
  Together AI, Fireworks AI, Perplexity, xAI, Cerebras, DeepInfra, Hugging Face,
  Qwen, and SambaNova
- Local LLM translation via LM Studio, Ollama, LocalAI, llama.cpp, or vLLM
- Google Translate (free key-less public endpoint as fallback, or optional Google Cloud Translation API v2 key)
- MyMemory Translation API (free without a key; optional email increases daily quota from 5,000 to 50,000 chars/day)
- DeepL API v2 (auto-detects Free `:fx` and Pro API keys)
- Offline word lookup using downloadable bilingual dictionaries
- Quick copy button in the panel translation popup and optional automatic copy to clipboard in widget settings
- Automatic system-locale UI localization via Plasma `i18n` (`pt_BR`, `pt`, `es`, with English fallback)

![Screenshot_20250210_040749](https://github.com/user-attachments/assets/eea9264d-33e8-4cd7-b1f5-c7f103f56c74)

## Compact panel version

When placed on a KDE Plasma panel, the widget switches automatically to a
compact inline bar instead of hiding behind an icon, while keeping the full
interface when added to the desktop.

- **Inline input field:** click to focus, type directly in the panel, and press
  **Enter** or click **Translate**.
- **Quick language swap:** displays the active language pair (e.g. `EN ⇄ PT`)
  and swaps source and target languages with a single click.
- **Result popup:** displays the translated text in a compact popup with a
  one-click copy button. Automatic clipboard copy and clearing the input field
  after translation can be enabled in the widget settings.

![Compact panel version](assets/compact-panel.jpg)

## Offline dictionaries

Open the widget configuration (**General → Offline Dictionaries**) or select
**offline** as the translation engine in the widget, choose the source and
target languages, and click **Download dictionary** while connected to the
internet. In widget settings, you can also download both directions at once,
view downloaded pairs, or clear saved dictionaries (remember to click **Apply**
or **OK** to save).

The selected dictionary data is saved in the widget configuration and can be
used without a network connection afterward. For pairs without a direct
dictionary, the widget downloads the two dictionaries needed to translate
through English.

Offline mode performs word-by-word lookup; it is not a sentence translation
model. Unknown words are left unchanged, so grammar and context are not
translated. The widget downloads the 5,000-entry dictionaries from MUSE by
Facebook Research
([dataset](https://github.com/facebookresearch/MUSE#ground-truth-bilingual-dictionaries),
[license](https://github.com/facebookresearch/MUSE/blob/main/LICENSE)), licensed
CC BY-NC 4.0 for non-commercial use. Chinese data does not distinguish Mandarin
from Cantonese.

## Roadmap:

- [ ] Add all languages / autoload available google languages
- [ ] Text To Speech
- [ ] Speech to Text
- [ ] Local Software Translation

---

This is for Plasma6 only.

## Debugging in the Plasma panel

Install the Qt QML extension for VS Code and the QML debugging plugins
(`sudo apt install qt6-qmltooling-plugins` on Ubuntu).

In Run and Debug, select **Conectar no Painel Real (Attach)** and press F5.
The preparation task updates the installed widget and restarts Plasma with
`PLASMA_ENABLE_QML_DEBUG=1`, listening on `127.0.0.1:3768`. Set a breakpoint
inside a handler in `contents/ui/main.qml`, then trigger it in the widget.

Run the task **Encerrar depuração do Plasma** to restart Plasma normally.
The debug service override is temporary and also expires at logout/reboot.
While debugging, use the preparation task instead of starting another
`plasmashell --replace` process, which would replace the debug server.
