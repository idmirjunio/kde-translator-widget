pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "OfflineDictionary.js" as OfflineDictionary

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
    property string cfg_offlineDictionaries: "{}"

    property bool offlineDownloadInProgress: false
    property string offlineDictionaryStatus: ""
    readonly property var downloadedDictionaries: OfflineDictionary.listDownloadedDictionaries(page.cfg_offlineDictionaries)

    function downloadSelectedDictionary() {
        if (page.offlineDownloadInProgress) {
            return;
        }

        page.offlineDownloadInProgress = true;
        OfflineDictionary.downloadPair(
            offlineFromCombo.currentText,
            offlineToCombo.currentText,
            page.cfg_offlineDictionaries,
            { bidirectional: offlineBidirectionalCheck.checked },
            {
                onProgress: function(message) {
                    page.offlineDictionaryStatus = message;
                },
                onComplete: function(result) {
                    page.offlineDownloadInProgress = false;
                    if (result.ok && !result.alreadyDownloaded) {
                        page.cfg_offlineDictionaries = result.cacheJson;
                        // qmllint disable unqualified
                        page.offlineDictionaryStatus = result.message + " " +
                            i18n("Click Apply or OK to save the downloaded dictionary.");
                        // qmllint enable unqualified
                    } else {
                        page.offlineDictionaryStatus = result.message;
                    }
                }
            }
        );
    }

    function clearDownloadedDictionaries() {
        if (page.offlineDownloadInProgress) {
            return;
        }
        page.cfg_offlineDictionaries = "{}";
        // qmllint disable unqualified
        page.offlineDictionaryStatus = i18n("Offline dictionaries cleared. Click Apply or OK to save.");
        // qmllint enable unqualified
    }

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

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Offline Dictionaries")
        }

        QQC2.ComboBox {
            id: offlineFromCombo
            Kirigami.FormData.label: i18n("Source Language")
            model: OfflineDictionary.supportedLanguages
            currentIndex: 0
            enabled: !page.offlineDownloadInProgress
        }

        QQC2.ComboBox {
            id: offlineToCombo
            Kirigami.FormData.label: i18n("Target Language")
            model: OfflineDictionary.supportedLanguages
            currentIndex: OfflineDictionary.supportedLanguages.indexOf("Portuguese (Brazil)")
            enabled: !page.offlineDownloadInProgress
        }

        QQC2.CheckBox {
            id: offlineBidirectionalCheck
            text: i18n("Download both directions (A ↔ B)")
            checked: true
            enabled: !page.offlineDownloadInProgress
        }

        RowLayout {
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                text: page.offlineDownloadInProgress
                    ? i18n("Downloading dictionary…")
                    : i18n("Download dictionary")
                icon.name: "download"
                enabled: !page.offlineDownloadInProgress
                onClicked: page.downloadSelectedDictionary()
            }

            QQC2.Button {
                text: i18n("Clear downloaded")
                icon.name: "edit-clear"
                enabled: !page.offlineDownloadInProgress && page.downloadedDictionaries.length > 0
                onClicked: page.clearDownloadedDictionaries()
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: i18n("Downloaded:")
            text: page.downloadedDictionaries.length > 0
                ? page.downloadedDictionaries.join(", ")
                : i18n("None")
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        QQC2.Label {
            text: page.offlineDictionaryStatus
            visible: page.offlineDictionaryStatus !== ""
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        QQC2.Label {
            text: i18n("Offline mode performs word-by-word lookup using MUSE 5,000-entry bilingual dictionaries (CC BY-NC 4.0, non-commercial use). Chinese data does not distinguish Mandarin from Cantonese.")
            wrapMode: Text.WordWrap
            opacity: 0.75
            Layout.fillWidth: true
        }
    }
}
