pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kquickcontrolsaddons as KQuickControlsAddons
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents

import "OfflineDictionary.js" as OfflineDictionary
import "TranslationServices.js" as TranslationServices

PlasmoidItem {
    id: root

    //Prefira a interface completa no desktop. Em um painel, o Plasma muda para
    //compactRepresentation quando a representação completa não cabe.
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar
        ? fullRepresentation
        : null
    switchWidth: 300
    switchHeight: 400

    //Armazena os idiomas selecionados e o mecanismo de tradução em sincronia com a configuração.
    readonly property string fromLang: Plasmoid.configuration.fromLang || "English"
    readonly property string toLang: Plasmoid.configuration.toLang || "Japanese"
    readonly property string translationEngine: Plasmoid.configuration.translationEngine || "ai"  // "offline", "google", "mymemory", "deepl", or "ai"
    readonly property bool autoCopyTranslation: Boolean(Plasmoid.configuration.autoCopyTranslation)
    readonly property bool clearInputAfterTranslation: Boolean(Plasmoid.configuration.clearInputAfterTranslation)

   //Histórico de conversas para o provedor de IA selecionado.
    property var aiChatHistory: []
    property string activeAiProvider: ""

    //Estado compartilhado usado por ambas as representações.
    property string translationOutput: ""
    property string panelResultText: ""
    property bool panelResultMode: false
    property bool translationInProgress: false
    property bool offlineDownloadInProgress: false
    property string offlineDictionaryStatus: ""
    property bool recentlyCopied: false

    KQuickControlsAddons.Clipboard {
        id: clipboard
    }

    Timer {
        id: copyFeedbackTimer
        interval: 1500
        onTriggered: root.recentlyCopied = false
    }

    onFromLangChanged: {
        root.offlineDictionaryStatus = "";
        root.aiChatHistory = [];
    }
    onToLangChanged: {
        root.offlineDictionaryStatus = "";
        root.aiChatHistory = [];
    }
    onTranslationEngineChanged: root.offlineDictionaryStatus = ""

    onExpandedChanged: {
        //Depois que o pop-up de resultado do painel for fechado, a representação completa deverá
        //retorna à interface normal da área de trabalho na próxima vez que for mostrado.
        if (!root.expanded) {
            root.panelResultMode = false;
            root.recentlyCopied = false;
            copyFeedbackTimer.stop();
        }
    }

    //Representação compacta usada em um painel: entrada e ação ficam diretamente
    //dentro do painel em vez de ficar escondido atrás de um ícone.
    compactRepresentation: FocusScope {
        id: compactRepresentationItem
        property bool activatingInput: false

        function activateInput() {
            //As janelas do painel rejeitam a entrada do teclado até que um miniaplicativo solicite.
            //O Plasma pode focar outro applet quando o status mudar, então foque
            //nosso campo depois e ignore essa perda temporária de foco.
            activatingInput = true;
            Plasmoid.status = PlasmaCore.Types.AcceptingInputStatus;
            panelInputField.forceActiveFocus(Qt.MouseFocusReason);
            if (Window.window) {
                Window.window.requestActivate();
            }
            activatingInput = false;
        }
         //Pede ao Plasma para aceitar a entrada, ativa a janela do painel e foca o campo
         //Quando o foco sai do widget, ele libera esse estado.
        function releaseInput() {
            if (!activatingInput && Plasmoid.status === PlasmaCore.Types.AcceptingInputStatus) {
                Plasmoid.status = PlasmaCore.Types.ActiveStatus;
            }
        }

        onActiveFocusChanged: {
            debugger;
            if (!activeFocus) {
                releaseInput();
            }
        }
        Window.onActiveChanged: {
            if (!Window.active) {
                releaseInput();
            }
        }
        onVisibleChanged: {
            if (!visible) {
                releaseInput();
            }
        }
        Component.onDestruction: releaseInput()

        //Dê à representação do painel uma pegada horizontal explícita.
        //Sem isso, o Plasma pode dimensionar o applet apenas a partir do botão e
        //deixa o TextField sem largura visível.
        implicitWidth: 420
        implicitHeight: compactLayout.implicitHeight
        Layout.minimumWidth: 300
        Layout.preferredWidth: 420
        Layout.maximumWidth: 580

        RowLayout {
            id: compactLayout
            anchors.fill: parent
            spacing: 4

            PlasmaComponents.TextField {
                id: panelInputField
                Layout.fillWidth: true
                Layout.minimumWidth: 160
                Layout.preferredWidth: 240
                placeholderText: "Enter text to translate"
                enabled: !root.translationInProgress
                activeFocusOnTab: true

                onPressed: function(event) {
                    if (event.button === Qt.LeftButton || event.button === Qt.MiddleButton) {
                        compactRepresentationItem.activateInput();
                    }
                }

                onAccepted: root.translateFromPanel(text, function() {
                    panelInputField.text = "";
                })
            }

            PlasmaComponents.Button {
                text: root.shortLanguageCode(root.fromLang) + " ⇄ " + root.shortLanguageCode(root.toLang)
                enabled: !root.translationInProgress && root.fromLang !== root.toLang
                onClicked: root.swapLanguages()

                PlasmaComponents.ToolTip {
                    text: "Swap languages (" + root.fromLang + " → " + root.toLang + ")"
                }
            }

            PlasmaComponents.Button {
                text: root.translationInProgress ? "…" : "Translate"
                enabled: !root.translationInProgress
                onClicked: root.translateFromPanel(panelInputField.text, function() {
                    panelInputField.text = "";
                })
            }
        }
    }

    //A representação pop-up/completa usa um carregador para que a tradução do painel possa
    //mostra apenas o seu resultado, enquanto o desktop mantém a interface de trabalho completa.
    fullRepresentation: Loader {
        id: fullRepresentationLoader
        Layout.minimumWidth: root.panelResultMode ? 360 : 300
        Layout.minimumHeight: root.panelResultMode ? 180 : 400
        Layout.preferredWidth: root.panelResultMode ? 360 : 300
        Layout.preferredHeight: root.panelResultMode ? 180 : 400
        sourceComponent: root.panelResultMode
            ? panelResultComponent
            : desktopRepresentationComponent
    }

    Component {
        id: desktopRepresentationComponent

        Item {
            implicitWidth: 300
            implicitHeight: 400

            Connections {
                target: root
                function onFromLangChanged() {
                    var idx = fromLangCombo.model.indexOf(root.fromLang);
                    if (idx >= 0 && fromLangCombo.currentIndex !== idx) {
                        fromLangCombo.currentIndex = idx;
                    }
                }
                function onToLangChanged() {
                    var idx = toLangCombo.model.indexOf(root.toLang);
                    if (idx >= 0 && toLangCombo.currentIndex !== idx) {
                        toLangCombo.currentIndex = idx;
                    }
                }
                function onTranslationEngineChanged() {
                    var idx = engineComboBox.model.indexOf(root.translationEngine);
                    if (idx >= 0 && engineComboBox.currentIndex !== idx) {
                        engineComboBox.currentIndex = idx;
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 10

                RowLayout {
                    spacing: 10

                    PlasmaComponents.ComboBox {
                        id: fromLangCombo
                        Layout.fillWidth: true
                        model: OfflineDictionary.supportedLanguages
                        currentIndex: Math.max(0, model.indexOf(root.fromLang))
                        onActivated: function(index) {
                            if (index >= 0 && root.fromLang !== model[index]) {
                                Plasmoid.configuration.fromLang = model[index];
                            }
                        }
                    }

                    PlasmaComponents.Button {
                        text: "⇄"
                        onClicked: root.swapLanguages()
                    }

                    PlasmaComponents.ComboBox {
                        id: toLangCombo
                        Layout.fillWidth: true
                        model: OfflineDictionary.supportedLanguages
                        currentIndex: Math.max(0, model.indexOf(root.toLang))
                        onActivated: function(index) {
                            if (index >= 0 && root.toLang !== model[index]) {
                                Plasmoid.configuration.toLang = model[index];
                            }
                        }
                    }
                }

                PlasmaComponents.TextArea {
                    id: inputTextField
                    placeholderText: "Enter text to translate"
                    readOnly: false
                    wrapMode: TextEdit.Wrap
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                PlasmaComponents.ComboBox {
                    id: engineComboBox
                    Layout.fillWidth: true
                    model: ["offline", "google", "mymemory", "deepl", "ai"]
                    currentIndex: Math.max(0, model.indexOf(root.translationEngine))
                    onActivated: function(index) {
                        if (index >= 0 && root.translationEngine !== model[index]) {
                            Plasmoid.configuration.translationEngine = model[index];
                        }
                    }
                }

                PlasmaComponents.Button {
                    text: root.offlineDownloadInProgress ? "Downloading dictionary…" : "Download dictionary"
                    visible: root.translationEngine === "offline"
                    enabled: !root.offlineDownloadInProgress && !root.translationInProgress
                    Layout.fillWidth: true
                    onClicked: root.downloadOfflineDictionaries()
                }

                PlasmaComponents.Label {
                    text: "Offline mode uses word lookup (MUSE, CC BY-NC 4.0). You can also manage dictionaries in widget settings."
                    visible: root.translationEngine === "offline"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                PlasmaComponents.Label {
                    text: root.offlineDictionaryStatus
                    visible: root.translationEngine === "offline" && root.offlineDictionaryStatus !== ""
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                RowLayout {
                    spacing: 10

                    PlasmaComponents.Button {
                        id: translateButton
                        text: root.translationInProgress ? "Translating…" : "Translate"
                        enabled: !root.translationInProgress
                        Layout.fillWidth: true
                        onClicked: root.translateText(inputTextField.text, function(result, isSuccess) {
                            root.translationOutput = result;
                            if (isSuccess && root.clearInputAfterTranslation) {
                                inputTextField.text = "";
                            }
                        })
                    }

                    PlasmaComponents.Button {
                        id: newTopicButton
                        text: "+"
                        visible: root.translationEngine === "ai"
                        enabled: !root.translationInProgress
                        Layout.preferredWidth: 40

                        PlasmaComponents.ToolTip {
                            text: "Start a new topic. The previously translated text is part of the AI conversation until a new topic is started, this is to help translation accuracy by keeping the AI aware of context."
                        }

                        onClicked: {
                            root.aiChatHistory = [];
                            root.activeAiProvider = "";
                            root.translationOutput = "New topic started. Conversation cleared.";
                        }
                    }
                }

                PlasmaComponents.TextArea {
                    id: outputTextArea
                    text: root.translationOutput
                    placeholderText: "Translation appears here..."
                    readOnly: true
                    wrapMode: TextEdit.Wrap
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
            }
        }
    }

    Component {
        id: panelResultComponent

        Item {
            implicitWidth: 360
            implicitHeight: 180

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    PlasmaComponents.Label {
                        text: root.recentlyCopied
                            ? "Copied to clipboard"
                            : root.shortLanguageCode(root.fromLang) + " → " + root.shortLanguageCode(root.toLang)
                        opacity: 0.75
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    PlasmaComponents.ToolButton {
                        icon.name: root.recentlyCopied ? "checkmark" : "edit-copy"
                        display: PlasmaComponents.AbstractButton.IconOnly
                        enabled: root.panelResultText.trim() !== ""
                        onClicked: root.copyToClipboard(root.panelResultText)

                        PlasmaComponents.ToolTip {
                            text: root.recentlyCopied ? "Copied!" : "Copy translation"
                        }
                    }
                }

                PlasmaComponents.TextArea {
                    text: root.panelResultText
                    placeholderText: "Translation appears here..."
                    readOnly: true
                    wrapMode: TextEdit.Wrap
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                PlasmaComponents.Button {
                    text: root.offlineDownloadInProgress ? "Downloading dictionary…" : "Download dictionary"
                    visible: root.translationEngine === "offline"
                    enabled: !root.offlineDownloadInProgress && !root.translationInProgress
                    Layout.fillWidth: true
                    onClicked: root.downloadOfflineDictionaries()
                }

                PlasmaComponents.Label {
                    text: root.offlineDictionaryStatus
                    visible: root.translationEngine === "offline" && root.offlineDictionaryStatus !== ""
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    function shortLanguageCode(language) {
        var code = OfflineDictionary.languageCodes[language];
        if (code) {
            return code.toUpperCase();
        }
        return language ? language.substring(0, 2).toUpperCase() : "?";
    }

    function swapLanguages() {
        if (root.fromLang === root.toLang) {
            return;
        }
        var temp = root.fromLang;
        Plasmoid.configuration.fromLang = root.toLang;
        Plasmoid.configuration.toLang = temp;
    }

    function copyToClipboard(text) {
        if (typeof text !== "string" || text.trim() === "") {
            return;
        }
        clipboard.content = text;
        root.recentlyCopied = true;
        copyFeedbackTimer.restart();
    }

    function translateFromPanel(text, clearInputCallback) {
        root.translateText(text, function(result, isSuccess) {
            root.panelResultText = result;
            root.panelResultMode = true;
            root.expanded = true;
            if (isSuccess && root.clearInputAfterTranslation && typeof clearInputCallback === "function") {
                clearInputCallback();
            }
        });
    }

    function completeTranslation(callback, result, isSuccess) {
        var succeeded = isSuccess === true;
        root.translationInProgress = false;
        if (succeeded && root.autoCopyTranslation) {
            root.copyToClipboard(result);
        }
        callback(result, succeeded);
    }

    // Execute a tradução usando o mecanismo selecionado. O chamador fornece o
    //destino para o resultado, permitindo que UIs de desktop e painel compartilhem isso
    //implementação assíncrona.
    function translateText(text, callback) {
        if (root.translationInProgress) {
            return;
        }

        if (text.trim() === "") {
            callback("Please enter text to translate.");
            return;
        }

        root.recentlyCopied = false;
        copyFeedbackTimer.stop();
        root.translationInProgress = true;

        if (root.translationEngine === "offline") {
            root.translateOfflineText(text, callback);
            return;
        }

        if (root.translationEngine === "google") {
            TranslationServices.translateGoogle(
                text,
                root.fromLang,
                root.toLang,
                Plasmoid.configuration.googleApiKey,
                { fallbackToPublic: true },
                function(result, ok) {
                    root.completeTranslation(callback, result, ok);
                }
            );
            return;
        }

        if (root.translationEngine === "mymemory") {
            TranslationServices.translateMyMemory(
                text,
                root.fromLang,
                root.toLang,
                Plasmoid.configuration.mymemoryEmail,
                null,
                function(result, ok) {
                    root.completeTranslation(callback, result, ok);
                }
            );
            return;
        }

        if (root.translationEngine === "deepl") {
            TranslationServices.translateDeepL(
                text,
                root.fromLang,
                root.toLang,
                Plasmoid.configuration.deeplApiKey,
                null,
                function(result, ok) {
                    root.completeTranslation(callback, result, ok);
                }
            );
            return;
        }

        if (root.translationEngine === "ai") {
            root.translateWithAiProvider(text, callback);
        }
    }

    function translateOfflineText(text, callback) {
        var parsedCache = OfflineDictionary.parseCache(Plasmoid.configuration.offlineDictionaries);
        if (!parsedCache.ok) {
            root.offlineDictionaryStatus = parsedCache.error;
            root.completeTranslation(callback, parsedCache.error, false);
            return;
        }

        var result = OfflineDictionary.translate(text, root.fromLang, root.toLang, parsedCache.cache);
        if (!result.ok) {
            root.offlineDictionaryStatus = result.error;
            root.completeTranslation(callback, result.error, false);
            return;
        }

        var pairLabel = root.fromLang + " → " + root.toLang;
        var hasTranslatedMatch = true;
        if (result.totalWords > 0 && result.matchedWords === 0) {
            hasTranslatedMatch = false;
            root.offlineDictionaryStatus = "No matching words found in the offline dictionary (" + pairLabel + ").";
        } else if (result.matchedWords < result.totalWords) {
            root.offlineDictionaryStatus = "Translated " + result.matchedWords + " of " + result.totalWords +
                " words using the saved offline dictionary (" + pairLabel + ").";
        } else {
            root.offlineDictionaryStatus = "Translation completed using the saved offline dictionary (" + pairLabel + ").";
        }
        root.completeTranslation(callback, result.text, hasTranslatedMatch);
    }

    function downloadOfflineDictionaries() {
        if (root.offlineDownloadInProgress) {
            return;
        }

        root.offlineDownloadInProgress = true;
        OfflineDictionary.downloadPair(
            root.fromLang,
            root.toLang,
            Plasmoid.configuration.offlineDictionaries,
            { bidirectional: false },
            {
                onProgress: function(message) {
                    root.offlineDictionaryStatus = message;
                },
                onComplete: function(result) {
                    root.offlineDownloadInProgress = false;
                    if (result.ok && !result.alreadyDownloaded) {
                        Plasmoid.configuration.offlineDictionaries = result.cacheJson;
                        root.offlineDictionaryStatus = result.message + " It is now available offline.";
                    } else {
                        root.offlineDictionaryStatus = result.message;
                    }
                }
            }
        );
    }

    function aiProviderDetails(provider) {
        switch (provider) {
        case "openai":
            return { url: "https://api.openai.com/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "lmstudio":
            return { url: "http://localhost:1234/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: false, defaultModel: "" };
        case "ollama":
            return { url: "http://localhost:11434/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: false, defaultModel: "" };
        case "localai":
            return { url: "http://localhost:8080/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: false, defaultModel: "" };
        case "llamacpp":
            return { url: "http://localhost:8080/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: false, defaultModel: "" };
        case "vllm":
            return { url: "http://localhost:8000/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: false, defaultModel: "" };
        case "gemini":
            return { url: "https://generativelanguage.googleapis.com/v1beta/models/", format: "gemini", auth: "google", requiresKey: true, defaultModel: "gemini-3.8-flash" };
        case "anthropic":
            return { url: "https://api.anthropic.com/v1/messages", format: "anthropic", auth: "anthropic", requiresKey: true, defaultModel: "" };
        case "groq":
            return { url: "https://api.groq.com/openai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "mistral":
            return { url: "https://api.mistral.ai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "mistral-small-latest" };
        case "deepseek":
            return { url: "https://api.deepseek.com/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "openrouter":
            return { url: "https://openrouter.ai/api/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "together":
            return { url: "https://api.together.ai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "fireworks":
            return { url: "https://api.fireworks.ai/inference/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "perplexity":
            return { url: "https://api.perplexity.ai/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "xai":
            return { url: "https://api.x.ai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "cerebras":
            return { url: "https://api.cerebras.ai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "deepinfra":
            return { url: "https://api.deepinfra.com/v1/openai/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "huggingface":
            return { url: "https://router.huggingface.co/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "qwen":
            return { url: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        case "sambanova":
            return { url: "https://api.sambanova.ai/v1/chat/completions", format: "openai", auth: "bearer", requiresKey: true, defaultModel: "" };
        default:
            return null;
        }
    }

    function failAiRequest(callback, result) {
        if (root.aiChatHistory.length > 0 &&
            root.aiChatHistory[root.aiChatHistory.length - 1].role === "user") {
            root.aiChatHistory.pop();
        }
        root.completeTranslation(callback, result, false);
    }

    function translateWithAiProvider(text, callback) {
        var provider = Plasmoid.configuration.aiProvider || "openai";
        var details = root.aiProviderDetails(provider);
        if (!details) {
            root.completeTranslation(callback, "Unknown AI provider selected in configuration.", false);
            return;
        }

        var apiKey = Plasmoid.configuration.openaiApiKey || "";
        if (details.requiresKey && !apiKey) {
            root.completeTranslation(callback, "API key not set for the selected AI provider.", false);
            return;
        }

        var model = (Plasmoid.configuration.aiModel || "").trim();
        if (!model && provider === "openai") {
            model = Plasmoid.configuration.openaiModel || "gpt-4o-mini";
        }
        if (!model) {
            model = details.defaultModel;
        }
        if (!model) {
            root.completeTranslation(callback, "Set a model identifier for the selected provider in configuration.", false);
            return;
        }

        if (root.activeAiProvider !== provider) {
            root.aiChatHistory = [];
            root.activeAiProvider = provider;
        }

        if (root.aiChatHistory.length === 0) {
            var systemPrompt = Plasmoid.configuration.systemPrompt
                .replace("${root.toLang}", root.toLang);
            root.aiChatHistory.push({ role: "system", content: systemPrompt });
        }
        root.aiChatHistory.push({ role: "user", content: text });

        var url = details.url;
        var payload;
        if (details.format === "gemini") {
            url += encodeURIComponent(model) + ":generateContent";
            var geminiContents = [];
            for (var i = 1; i < root.aiChatHistory.length; i++) {
                geminiContents.push({
                    role: root.aiChatHistory[i].role === "assistant" ? "model" : "user",
                    parts: [{ text: root.aiChatHistory[i].content }]
                });
            }
            payload = {
                systemInstruction: { parts: [{ text: root.aiChatHistory[0].content }] },
                contents: geminiContents,
                generationConfig: { temperature: 0.3 }
            };
        } else if (details.format === "anthropic") {
            payload = {
                model: model,
                max_tokens: 2048,
                system: root.aiChatHistory[0].content,
                messages: root.aiChatHistory.slice(1)
            };
        } else {
            payload = {
                model: model,
                messages: root.aiChatHistory
            };
        }

        var xhr = new XMLHttpRequest();
        var finished = false;
        xhr.open("POST", url);
        xhr.setRequestHeader("Content-Type", "application/json");
        if (apiKey && details.requiresKey) {
            if (details.auth === "google") {
                xhr.setRequestHeader("x-goog-api-key", apiKey);
            } else if (details.auth === "anthropic") {
                xhr.setRequestHeader("x-api-key", apiKey);
                xhr.setRequestHeader("anthropic-version", "2023-06-01");
            } else {
                xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
            }
        }

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || finished) {
                return;
            }
            finished = true;

            if (xhr.status < 200 || xhr.status >= 300) {
                root.failAiRequest(callback, "Translation error: " + xhr.status);
                return;
            }

            try {
                var response = JSON.parse(xhr.responseText);
                var translatedText = "";
                if (details.format === "gemini") {
                    var parts = response.candidates && response.candidates.length > 0
                        ? response.candidates[0].content.parts
                        : [];
                    for (var partIndex = 0; partIndex < parts.length; partIndex++) {
                        if (parts[partIndex].text) {
                            translatedText += parts[partIndex].text;
                        }
                    }
                } else if (details.format === "anthropic") {
                    var blocks = response.content || [];
                    for (var blockIndex = 0; blockIndex < blocks.length; blockIndex++) {
                        if (blocks[blockIndex].type === "text") {
                            translatedText += blocks[blockIndex].text;
                        }
                    }
                } else if (response.choices && response.choices.length > 0 &&
                           response.choices[0].message) {
                    var content = response.choices[0].message.content;
                    if (typeof content === "string") {
                        translatedText = content;
                    } else if (content instanceof Array) {
                        for (var contentIndex = 0; contentIndex < content.length; contentIndex++) {
                            if (content[contentIndex].text) {
                                translatedText += content[contentIndex].text;
                            }
                        }
                    }
                }

                translatedText = translatedText.trim();
                if (!translatedText) {
                    root.failAiRequest(callback, "Translation error: unexpected response.");
                    return;
                }

                root.aiChatHistory.push({ role: "assistant", content: translatedText });
                root.completeTranslation(callback, translatedText, true);
            } catch (error) {
                root.failAiRequest(callback, "Translation error: invalid response.");
            }
        };
        xhr.onerror = function() {
            if (finished) {
                return;
            }
            finished = true;
            root.failAiRequest(callback, "Translation error: network failure.");
        };
        xhr.send(JSON.stringify(payload));
    }
}
