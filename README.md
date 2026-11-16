# KDE Translator Widget

## Features:

- AI translation via OpenAI, Gemini, Claude, Groq, Mistral, DeepSeek, OpenRouter,
  Together AI, Fireworks AI, Perplexity, xAI, Cerebras, DeepInfra, Hugging Face,
  Qwen, and SambaNova
- Local LLM translation via LM Studio, Ollama, LocalAI, llama.cpp, or vLLM
- Google Translate (using google API)
- Local Software Translation (TODO)

![Screenshot_20250210_040749](https://github.com/user-attachments/assets/eea9264d-33e8-4cd7-b1f5-c7f103f56c74)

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
