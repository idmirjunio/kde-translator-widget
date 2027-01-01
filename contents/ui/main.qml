pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents

import "OfflineDictionary.js" as OfflineDictionary

PlasmoidItem {
    id: root

    //Prefira a interface completa no desktop. Em um painel, o Plasma muda para
    //compactRepresentation quando a representação completa não cabe.
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar
        ? fullRepresentation
        : null
    switchWidth: 300
    switchHeight: 400

    //Armazena os idiomas selecionados e o mecanismo de tradução.
    property string fromLang: "English"
    property string toLang: "Japanese"
    property string translationEngine: "ai"  // "offline", "google", or "ai"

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

    onFromLangChanged: root.offlineDictionaryStatus = ""
    onToLangChanged: root.offlineDictionaryStatus = ""
    onTranslationEngineChanged: root.offlineDictionaryStatus = ""

    onExpandedChanged: {
        //Depois que o pop-up de resultado do painel for fechado, a representação completa deverá
        //retorna à interface normal da área de trabalho na próxima vez que for mostrado.
        if (!root.expanded) {
            root.panelResultMode = false;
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
        implicitWidth: 360
        implicitHeight: compactLayout.implicitHeight
        Layout.minimumWidth: 260
        Layout.preferredWidth: 360
        Layout.maximumWidth: 520

        RowLayout {
            id: compactLayout
            anchors.fill: parent
            spacing: 4

            PlasmaComponents.TextField {
                id: panelInputField
                Layout.fillWidth: true
                Layout.minimumWidth: 200
                Layout.preferredWidth: 260
                placeholderText: "Enter text to translate"
                enabled: !root.translationInProgress
                activeFocusOnTab: true

                onPressed: function(event) {
                    if (event.button === Qt.LeftButton || event.button === Qt.MiddleButton) {
                        compactRepresentationItem.activateInput();
                    }
                }

                onAccepted: root.translateFromPanel(text)
            }

            PlasmaComponents.Button {
                text: root.translationInProgress ? "…" : "Translate"
                enabled: !root.translationInProgress
                onClicked: root.translateFromPanel(panelInputField.text)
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

            ColumnLayout {
                anchors.fill: parent
                spacing: 10

                RowLayout {
                    spacing: 10

                    PlasmaComponents.ComboBox {
                        id: fromLangCombo
                        Layout.fillWidth: true
                        model: OfflineDictionary.supportedLanguages
                        currentIndex: model.indexOf(root.fromLang)
                        onCurrentIndexChanged: {
                            if (currentIndex >= 0 && root.fromLang !== model[currentIndex]) {
                                root.fromLang = model[currentIndex]
                            }
                        }
                    }

                    PlasmaComponents.Button {
                        text: "⇄"
                        onClicked: {
                            var temp = root.fromLang;
                            root.fromLang = root.toLang;
                            root.toLang = temp;
                            fromLangCombo.currentIndex = fromLangCombo.model.indexOf(root.fromLang)
                            toLangCombo.currentIndex = toLangCombo.model.indexOf(root.toLang)
                        }
                    }

                    PlasmaComponents.ComboBox {
                        id: toLangCombo
                        Layout.fillWidth: true
                        model: OfflineDictionary.supportedLanguages
                        currentIndex: model.indexOf(root.toLang)
                        onCurrentIndexChanged: {
                            if (currentIndex >= 0 && root.toLang !== model[currentIndex]) {
                                root.toLang = model[currentIndex]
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
                    model: ["offline", "google", "ai"]
                    currentIndex: model.indexOf(root.translationEngine)
                    onCurrentIndexChanged: {
                        if (currentIndex >= 0 && root.translationEngine !== model[currentIndex]) {
                            root.translationEngine = model[currentIndex]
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
                        onClicked: root.translateText(inputTextField.text, function(result) {
                            root.translationOutput = result;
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

    function translateFromPanel(text) {
        root.translateText(text, function(result) {
            root.panelResultText = result;
            root.panelResultMode = true;
            root.expanded = true;
        });
    }

    function completeTranslation(callback, result) {
        root.translationInProgress = false;
        callback(result);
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

        root.translationInProgress = true;

        if (root.translationEngine === "offline") {
            root.translateOfflineText(text, callback);
            return;
        }

        if (root.translationEngine === "google") {
            var googleApiKey = Plasmoid.configuration.googleApiKey;
            if (!googleApiKey) {
                root.completeTranslation(callback, "Google API key not set in configuration.");
                return;
            }

            var googleUrl = "https://translation.googleapis.com/language/translate/v2?key=" + googleApiKey;
            var googleParams = {
                q: text,
                source: root.googleLanguageCode(root.fromLang),
                target: root.googleLanguageCode(root.toLang),
                format: "text"
            };

            var googleXhr = new XMLHttpRequest();
            googleXhr.open("POST", googleUrl);
            googleXhr.setRequestHeader("Content-Type", "application/json");
            googleXhr.onreadystatechange = function() {
                if (googleXhr.readyState !== XMLHttpRequest.DONE) {
                    return;
                }

                var result = "Translation error: " + googleXhr.status;
                if (googleXhr.status === 200) {
                    try {
                        var response = JSON.parse(googleXhr.responseText);
                        if (response.data && response.data.translations &&
                            response.data.translations.length > 0) {
                            result = response.data.translations[0].translatedText;
                        } else {
                            result = "Translation error: unexpected response.";
                        }
                    } catch (error) {
                        result = "Translation error: invalid response.";
                    }
                }

                root.completeTranslation(callback, result);
            };
            googleXhr.onerror = function() {
                root.completeTranslation(callback, "Translation error: network failure.");
            };
            googleXhr.send(JSON.stringify(googleParams));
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
            root.completeTranslation(callback, parsedCache.error);
            return;
        }

        var result = OfflineDictionary.translate(text, root.fromLang, root.toLang, parsedCache.cache);
        if (!result.ok) {
            root.offlineDictionaryStatus = result.error;
            root.completeTranslation(callback, result.error);
            return;
        }

        root.offlineDictionaryStatus = "Translation completed using the saved offline dictionary.";
        root.completeTranslation(callback, result.text);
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

    function googleLanguageCode(language) {
        // Google Translate expects language codes rather than the display names
        // shown in the language selectors.
        if (language === "Portuguese (Brazil)") {
            return "pt";
        }
        return language;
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
        root.completeTranslation(callback, result);
    }

    function translateWithAiProvider(text, callback) {
        var provider = Plasmoid.configuration.aiProvider || "openai";
        var details = root.aiProviderDetails(provider);
        if (!details) {
            root.completeTranslation(callback, "Unknown AI provider selected in configuration.");
            return;
        }

        var apiKey = Plasmoid.configuration.openaiApiKey || "";
        if (details.requiresKey && !apiKey) {
            root.completeTranslation(callback, "API key not set for the selected AI provider.");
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
            root.completeTranslation(callback, "Set a model identifier for the selected provider in configuration.");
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
                root.completeTranslation(callback, translatedText);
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
