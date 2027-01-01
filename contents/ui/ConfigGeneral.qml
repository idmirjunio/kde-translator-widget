import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: page
    width: childrenRect.width
    height: childrenRect.height

    property alias cfg_googleApiKey: googleKeyField.text
    // Keep using the existing setting so current OpenAI keys remain available.
    property alias cfg_openaiApiKey: aiKeyField.text
    property alias cfg_aiProvider: aiProviderCombo.currentValue
    property alias cfg_aiModel: aiModelField.text
    property alias cfg_systemPrompt: systemPromptField.text

    // i18n() é injetada em tempo de execução pelo Plasma (KLocalizedContext)
    // qmllint disable unqualified
    Kirigami.FormLayout {
        anchors.left: parent.left
        anchors.right: parent.right

        QQC2.TextField {
            id: googleKeyField
            Kirigami.FormData.label: i18n("Google Translate API Key")
            placeholderText: i18n("Enter your Google Translate API key")
        }

        QQC2.ComboBox {
            id: aiProviderCombo
            Kirigami.FormData.label: i18n("AI Provider")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "OpenAI (GPT)", value: "openai" },
                { text: "LM Studio", value: "lmstudio" },
                { text: "Ollama", value: "ollama" },
                { text: "LocalAI", value: "localai" },
                { text: "llama.cpp server", value: "llamacpp" },
                { text: "vLLM", value: "vllm" },
                { text: "Google Gemini", value: "gemini" },
                { text: "Anthropic (Claude)", value: "anthropic" },
                { text: "Groq", value: "groq" },
                { text: "Mistral AI", value: "mistral" },
                { text: "DeepSeek", value: "deepseek" },
                { text: "OpenRouter", value: "openrouter" },
                { text: "Together AI", value: "together" },
                { text: "Fireworks AI", value: "fireworks" },
                { text: "Perplexity", value: "perplexity" },
                { text: "xAI (Grok)", value: "xai" },
                { text: "Cerebras", value: "cerebras" },
                { text: "DeepInfra", value: "deepinfra" },
                { text: "Hugging Face", value: "huggingface" },
                { text: "Qwen (DashScope)", value: "qwen" },
                { text: "SambaNova", value: "sambanova" }
            ]
        }

        QQC2.TextField {
            id: aiKeyField
            Kirigami.FormData.label: i18n("AI Provider API Key")
            visible: ["lmstudio", "ollama", "localai", "llamacpp", "vllm"].indexOf(aiProviderCombo.currentValue) < 0
            echoMode: TextInput.Password
            placeholderText: i18n("API key")
        }

        QQC2.TextField {
            id: aiModelField
            Kirigami.FormData.label: i18n("AI Model")
            placeholderText: aiProviderCombo.currentValue === "lmstudio"
                ? i18n("Enter the model identifier loaded in LM Studio")
                : aiProviderCombo.currentValue === "ollama"
                    ? i18n("Enter an installed Ollama model, e.g. llama3.2")
                    : ["localai", "llamacpp", "vllm"].indexOf(aiProviderCombo.currentValue) >= 0
                        ? i18n("Enter the model identifier served locally")
                        : ["openai", "gemini", "mistral"].indexOf(aiProviderCombo.currentValue) >= 0
                            ? i18n("Leave blank to use the provider default, or enter a model identifier")
                            : i18n("Ex: qwen/qwen3.5-2b")
        }

        QQC2.TextField {
            id: systemPromptField
            Kirigami.FormData.label: i18n("System Prompt")
            placeholderText: i18n("Ex: Traduza o texto para o idioma X")
        }
    }
}
