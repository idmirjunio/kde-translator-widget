pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

import "OfflineDictionary.js" as OfflineDictionary

KCM.SimpleKCM {
    id: page

    property string cfg_translationEngine: "ai"
    property string cfg_fromLang: "English"
    property string cfg_toLang: "Japanese"
    property alias cfg_autoCopyTranslation: autoCopyCheckBox.checked
    property alias cfg_clearInputAfterTranslation: clearInputCheckBox.checked
    property alias cfg_googleApiKey: googleKeyField.text
    property alias cfg_mymemoryEmail: mymemoryEmailField.text
    property alias cfg_deeplApiKey: deeplKeyField.text
    // Keep using the existing setting so current OpenAI keys remain available.
    property alias cfg_openaiApiKey: aiKeyField.text
    property string cfg_aiProvider: "openai"
    property alias cfg_aiModel: aiModelField.text
    property alias cfg_systemPrompt: systemPromptField.text
    property string cfg_offlineDictionaries: "{}"
    // Não exibido, mas declarado para que o Plasma consiga injetar todas as chaves do main.xml.
    property string cfg_openaiModel: "gpt-4o-mini"

    // O Plasma 6 também injeta os valores padrão (cfg_<chave>Default) de cada entrada.
    property string cfg_translationEngineDefault
    property string cfg_fromLangDefault
    property string cfg_toLangDefault
    property bool cfg_autoCopyTranslationDefault
    property bool cfg_clearInputAfterTranslationDefault
    property string cfg_googleApiKeyDefault
    property string cfg_mymemoryEmailDefault
    property string cfg_deeplApiKeyDefault
    property string cfg_openaiApiKeyDefault
    property string cfg_openaiModelDefault
    property string cfg_aiProviderDefault
    property string cfg_aiModelDefault
    property string cfg_systemPromptDefault
    property string cfg_offlineDictionariesDefault

    property bool _ready: false
    property bool _syncingControls: false
    property bool offlineDownloadInProgress: false
    property string offlineDictionaryStatus: ""
    readonly property var downloadedDictionaries: OfflineDictionary.listDownloadedDictionaries(page.cfg_offlineDictionaries)
    readonly property var localizedLanguages: OfflineDictionary.languageModel(page.tr)

    function tr(text, a1, a2, a3) {
        // i18n() é injetada em tempo de execução pelo Plasma (KLocalizedContext)
        // qmllint disable unqualified
        if (a1 === undefined) return i18n(text);
        if (a2 === undefined) return i18n(text, a1);
        if (a3 === undefined) return i18n(text, a1, a2);
        return i18n(text, a1, a2, a3);
        // qmllint enable unqualified
    }

    function findValueIndex(modelList, targetValue) {
        if (!modelList) {
            return 0;
        }
        for (var i = 0; i < modelList.length; i++) {
            if (modelList[i].value === targetValue) {
                return i;
            }
        }
        return 0;
    }

    function syncControlsFromConfig() {
        page._syncingControls = true;

        var engineIdx = page.findValueIndex(translationEngineCombo.model, page.cfg_translationEngine);
        if (translationEngineCombo.currentIndex !== engineIdx) {
            translationEngineCombo.currentIndex = engineIdx;
        }

        var fromIdx = page.findValueIndex(fromLangCombo.model, page.cfg_fromLang);
        if (fromLangCombo.currentIndex !== fromIdx) {
            fromLangCombo.currentIndex = fromIdx;
        }

        var toIdx = page.findValueIndex(toLangCombo.model, page.cfg_toLang);
        if (toLangCombo.currentIndex !== toIdx) {
            toLangCombo.currentIndex = toIdx;
        }

        var providerIdx = page.findValueIndex(aiProviderCombo.model, page.cfg_aiProvider);
        if (aiProviderCombo.currentIndex !== providerIdx) {
            aiProviderCombo.currentIndex = providerIdx;
        }

        page._syncingControls = false;
    }

    Component.onCompleted: {
        page.syncControlsFromConfig();
        page._ready = true;
    }

    onCfg_translationEngineChanged: {
        if (page._ready && !page._syncingControls) {
            page.syncControlsFromConfig();
        }
    }

    onCfg_fromLangChanged: {
        if (page._ready && !page._syncingControls) {
            page.syncControlsFromConfig();
        }
    }

    onCfg_toLangChanged: {
        if (page._ready && !page._syncingControls) {
            page.syncControlsFromConfig();
        }
    }

    onCfg_aiProviderChanged: {
        if (page._ready && !page._syncingControls) {
            page.syncControlsFromConfig();
        }
    }

    function swapLanguages() {
        if (page.offlineDownloadInProgress || page.cfg_fromLang === page.cfg_toLang) {
            return;
        }
        var temp = page.cfg_fromLang;
        page.cfg_fromLang = page.cfg_toLang;
        page.cfg_toLang = temp;
        page.offlineDictionaryStatus = "";
    }

    function downloadSelectedDictionary() {
        if (page.offlineDownloadInProgress) {
            return;
        }

        page.offlineDownloadInProgress = true;
        OfflineDictionary.downloadPair(
            page.cfg_fromLang,
            page.cfg_toLang,
            page.cfg_offlineDictionaries,
            { bidirectional: offlineBidirectionalCheck.checked, tr: page.tr },
            {
                onProgress: function(message) {
                    page.offlineDictionaryStatus = message;
                },
                onComplete: function(result) {
                    page.offlineDownloadInProgress = false;
                    if (result.ok && !result.alreadyDownloaded) {
                        page.cfg_offlineDictionaries = result.cacheJson;
                        page.offlineDictionaryStatus = result.message + " " +
                            page.tr("Click Apply or OK to save the downloaded dictionary.");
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
        page.offlineDictionaryStatus = page.tr("Offline dictionaries cleared. Click Apply or OK to save.");
    }

    // i18n() é injetada em tempo de execução pelo Plasma (KLocalizedContext)
    // qmllint disable unqualified
    Kirigami.FormLayout {
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Translation")
        }

        QQC2.ComboBox {
            id: translationEngineCombo
            Kirigami.FormData.label: i18n("Translation Mode")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("AI"), value: "ai" },
                { text: i18n("Google Translate"), value: "google" },
                { text: i18n("MyMemory"), value: "mymemory" },
                { text: i18n("DeepL"), value: "deepl" },
                { text: i18n("Offline Dictionary"), value: "offline" }
            ]
            function applySelection(index) {
                if (index >= 0 && index < model.length && page.cfg_translationEngine !== model[index].value) {
                    page.cfg_translationEngine = model[index].value;
                }
            }
            onActivated: function(index) { applySelection(index); }
            onCurrentIndexChanged: {
                if (page._ready && !page._syncingControls) {
                    applySelection(currentIndex);
                }
            }
        }

        QQC2.ComboBox {
            id: fromLangCombo
            Kirigami.FormData.label: i18n("Source Language")
            textRole: "text"
            valueRole: "value"
            model: page.localizedLanguages
            enabled: !page.offlineDownloadInProgress
            function applySelection(index) {
                if (index >= 0 && index < model.length) {
                    var selected = model[index].value;
                    if (page.cfg_fromLang !== selected) {
                        page.cfg_fromLang = selected;
                        page.offlineDictionaryStatus = "";
                    }
                }
            }
            onActivated: function(index) { applySelection(index); }
            onCurrentIndexChanged: {
                if (page._ready && !page._syncingControls) {
                    applySelection(currentIndex);
                }
            }
        }

        QQC2.ComboBox {
            id: toLangCombo
            Kirigami.FormData.label: i18n("Target Language")
            textRole: "text"
            valueRole: "value"
            model: page.localizedLanguages
            enabled: !page.offlineDownloadInProgress
            function applySelection(index) {
                if (index >= 0 && index < model.length) {
                    var selected = model[index].value;
                    if (page.cfg_toLang !== selected) {
                        page.cfg_toLang = selected;
                        page.offlineDictionaryStatus = "";
                    }
                }
            }
            onActivated: function(index) { applySelection(index); }
            onCurrentIndexChanged: {
                if (page._ready && !page._syncingControls) {
                    applySelection(currentIndex);
                }
            }
        }

        QQC2.Button {
            text: i18n("Swap Languages (⇄)")
            icon.name: "object-flip-horizontal"
            enabled: !page.offlineDownloadInProgress && page.cfg_fromLang !== page.cfg_toLang
            onClicked: page.swapLanguages()
        }

        QQC2.CheckBox {
            id: autoCopyCheckBox
            Kirigami.FormData.label: i18n("Clipboard")
            text: i18n("Automatically copy translations to clipboard")
        }

        QQC2.CheckBox {
            id: clearInputCheckBox
            Kirigami.FormData.label: i18n("Input")
            text: i18n("Clear input field after translation")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Offline Dictionaries")
        }

        QQC2.Label {
            Kirigami.FormData.label: i18n("Selected Pair:")
            text: OfflineDictionary.localizedLanguageName(page.cfg_fromLang, page.tr) +
                (offlineBidirectionalCheck.checked ? " ↔ " : " → ") +
                OfflineDictionary.localizedLanguageName(page.cfg_toLang, page.tr)
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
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

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("API & AI Providers")
        }

        QQC2.TextField {
            id: googleKeyField
            Kirigami.FormData.label: i18n("Google Translate API Key")
            echoMode: TextInput.Password
            placeholderText: i18n("Optional — leave blank to use free public endpoint")
        }

        QQC2.TextField {
            id: mymemoryEmailField
            Kirigami.FormData.label: i18n("MyMemory Email (Optional)")
            placeholderText: i18n("Optional — raises free quota from 5,000 to 50,000 chars/day")
        }

        QQC2.TextField {
            id: deeplKeyField
            Kirigami.FormData.label: i18n("DeepL API Key")
            echoMode: TextInput.Password
            placeholderText: i18n("Free (:fx) and Pro keys are detected automatically")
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
            function applySelection(index) {
                if (index >= 0 && index < model.length && page.cfg_aiProvider !== model[index].value) {
                    page.cfg_aiProvider = model[index].value;
                }
            }
            onActivated: function(index) { applySelection(index); }
            onCurrentIndexChanged: {
                if (page._ready && !page._syncingControls) {
                    applySelection(currentIndex);
                }
            }
        }

        QQC2.TextField {
            id: aiKeyField
            Kirigami.FormData.label: i18n("AI Provider API Key")
            visible: ["lmstudio", "ollama", "localai", "llamacpp", "vllm"].indexOf(page.cfg_aiProvider) < 0
            echoMode: TextInput.Password
            placeholderText: i18n("API key")
        }

        QQC2.TextField {
            id: aiModelField
            Kirigami.FormData.label: i18n("AI Model")
            placeholderText: page.cfg_aiProvider === "lmstudio"
                ? i18n("Enter the model identifier loaded in LM Studio")
                : page.cfg_aiProvider === "ollama"
                    ? i18n("Enter an installed Ollama model, e.g. llama3.2")
                    : ["localai", "llamacpp", "vllm"].indexOf(page.cfg_aiProvider) >= 0
                        ? i18n("Enter the model identifier served locally")
                        : ["openai", "gemini", "mistral"].indexOf(page.cfg_aiProvider) >= 0
                            ? i18n("Leave blank to use the provider default, or enter a model identifier")
                            : i18n("e.g. qwen/qwen3.5-2b")
        }

        QQC2.TextField {
            id: systemPromptField
            Kirigami.FormData.label: i18n("System Prompt")
            placeholderText: i18n("e.g. Translate the text into language X")
        }
    }
}
