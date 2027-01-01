.pragma library

var googleLanguageCodes = {
    "English": "en",
    "Spanish": "es",
    "German": "de",
    "French": "fr",
    "Italian": "it",
    "Japanese": "ja",
    "Chinese (Mandarin)": "zh-CN",
    "Chinese (Cantonese)": "zh-TW",
    "Russian": "ru",
    "Portuguese (Brazil)": "pt"
};

var myMemoryLanguageCodes = {
    "English": "en",
    "Spanish": "es",
    "German": "de",
    "French": "fr",
    "Italian": "it",
    "Japanese": "ja",
    "Chinese (Mandarin)": "zh-CN",
    "Chinese (Cantonese)": "zh-TW",
    "Russian": "ru",
    "Portuguese (Brazil)": "pt-BR"
};

var deepLSourceCodes = {
    "English": "EN",
    "Spanish": "ES",
    "German": "DE",
    "French": "FR",
    "Italian": "IT",
    "Japanese": "JA",
    "Chinese (Mandarin)": "ZH",
    "Chinese (Cantonese)": "ZH",
    "Russian": "RU",
    "Portuguese (Brazil)": "PT"
};

var deepLTargetCodes = {
    "English": "EN-US",
    "Spanish": "ES",
    "German": "DE",
    "French": "FR",
    "Italian": "IT",
    "Japanese": "JA",
    "Chinese (Mandarin)": "ZH-HANS",
    "Chinese (Cantonese)": "ZH-HANT",
    "Russian": "RU",
    "Portuguese (Brazil)": "PT-BR"
};

function defaultTr(message) {
    var out = String(message);
    for (var i = 1; i < arguments.length; i++) {
        out = out.replace("%" + i, String(arguments[i]));
    }
    return out;
}

function googleLanguageCode(language) {
    return googleLanguageCodes[language] || language;
}

function myMemoryLanguageCode(language) {
    return myMemoryLanguageCodes[language] || language;
}

function deepLLanguageCode(language, isTarget) {
    var table = isTarget ? deepLTargetCodes : deepLSourceCodes;
    return table[language] || "";
}

function deepLEndpoint(apiKey) {
    var trimmed = (apiKey || "").trim();
    if (trimmed.length >= 3 && trimmed.slice(-3) === ":fx") {
        return "https://api-free.deepl.com/v2/translate";
    }
    return "https://api.deepl.com/v2/translate";
}

function parseGooglePublicResponse(responseText, trFn) {
    var tr = typeof trFn === "function" ? trFn : defaultTr;
    if (typeof responseText === "string" && responseText.trim().charAt(0) === "<") {
        return {
            ok: false,
            error: tr("Google public endpoint blocked automated requests. Try MyMemory, DeepL, AI, or configure a Google API key.")
        };
    }

    try {
        var data = JSON.parse(responseText);
        if (!data || !(data instanceof Array) || !(data[0] instanceof Array)) {
            return { ok: false, error: tr("Translation error: unexpected response.") };
        }

        var translated = "";
        for (var i = 0; i < data[0].length; i++) {
            var segment = data[0][i];
            if (segment instanceof Array && typeof segment[0] === "string") {
                translated += segment[0];
            }
        }

        if (!translated) {
            return { ok: false, error: tr("Translation error: unexpected response.") };
        }
        return { ok: true, text: translated };
    } catch (error) {
        return { ok: false, error: tr("Translation error: invalid response.") };
    }
}

function translateGooglePublic(text, fromLanguage, toLanguage, options, callback) {
    var opts = options || {};
    var tr = typeof opts.tr === "function" ? opts.tr : defaultTr;
    var createXhr = opts.createXhr || function() { return new XMLHttpRequest(); };
    var sourceCode = googleLanguageCode(fromLanguage);
    var targetCode = googleLanguageCode(toLanguage);

    if (sourceCode === targetCode) {
        callback(text, true);
        return;
    }

    var url = "https://translate.googleapis.com/translate_a/single" +
        "?client=gtx" +
        "&sl=" + encodeURIComponent(sourceCode) +
        "&tl=" + encodeURIComponent(targetCode) +
        "&dt=t" +
        "&q=" + encodeURIComponent(text);

    var xhr = createXhr();
    var finished = false;
    xhr.open("GET", url);
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== 4 || finished) {
            return;
        }
        finished = true;

        if (xhr.status !== 200) {
            if (xhr.status === 429) {
                callback(tr("Google Translate rate limit exceeded. Try again shortly or configure an API key."), false);
            } else {
                callback(tr("Translation error: %1", xhr.status), false);
            }
            return;
        }

        var parsed = parseGooglePublicResponse(xhr.responseText, tr);
        callback(parsed.ok ? parsed.text : parsed.error, parsed.ok);
    };
    xhr.onerror = function() {
        if (!finished) {
            finished = true;
            callback(tr("Translation error: network failure."), false);
        }
    };
    xhr.send();
}

function translateGoogle(text, fromLanguage, toLanguage, apiKey, options, callback) {
    var opts = options || {};
    var tr = typeof opts.tr === "function" ? opts.tr : defaultTr;
    var trimmedKey = (apiKey || "").trim();
    var fallbackToPublic = opts.fallbackToPublic !== false;

    if (!trimmedKey) {
        translateGooglePublic(text, fromLanguage, toLanguage, opts, callback);
        return;
    }

    var sourceCode = googleLanguageCode(fromLanguage);
    var targetCode = googleLanguageCode(toLanguage);
    if (sourceCode === targetCode) {
        callback(text, true);
        return;
    }

    var createXhr = opts.createXhr || function() { return new XMLHttpRequest(); };
    var url = "https://translation.googleapis.com/language/translate/v2?key=" + encodeURIComponent(trimmedKey);
    var params = {
        q: text,
        source: sourceCode,
        target: targetCode,
        format: "text"
    };

    var xhr = createXhr();
    var finished = false;
    xhr.open("POST", url);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== 4 || finished) {
            return;
        }
        finished = true;

        if (xhr.status === 200) {
            try {
                var response = JSON.parse(xhr.responseText);
                if (response.data && response.data.translations &&
                    response.data.translations.length > 0) {
                    callback(response.data.translations[0].translatedText, true);
                    return;
                }
                callback(tr("Translation error: unexpected response."), false);
            } catch (error) {
                callback(tr("Translation error: invalid response."), false);
            }
            return;
        }

        if (fallbackToPublic && (xhr.status === 400 || xhr.status === 401 || xhr.status === 403 || xhr.status === 429)) {
            translateGooglePublic(text, fromLanguage, toLanguage, opts, callback);
            return;
        }

        callback(tr("Translation error: %1", xhr.status), false);
    };
    xhr.onerror = function() {
        if (!finished) {
            finished = true;
            callback(tr("Translation error: network failure."), false);
        }
    };
    xhr.send(JSON.stringify(params));
}

function translateMyMemory(text, fromLanguage, toLanguage, email, options, callback) {
    var opts = options || {};
    var tr = typeof opts.tr === "function" ? opts.tr : defaultTr;
    var createXhr = opts.createXhr || function() { return new XMLHttpRequest(); };
    var sourceCode = myMemoryLanguageCode(fromLanguage);
    var targetCode = myMemoryLanguageCode(toLanguage);

    if (sourceCode === targetCode) {
        callback(text, true);
        return;
    }

    var url = "https://api.mymemory.translated.net/get" +
        "?q=" + encodeURIComponent(text) +
        "&langpair=" + encodeURIComponent(sourceCode + "|" + targetCode);

    var trimmedEmail = (email || "").trim();
    if (trimmedEmail) {
        url += "&de=" + encodeURIComponent(trimmedEmail);
    }

    var xhr = createXhr();
    var finished = false;
    xhr.open("GET", url);
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== 4 || finished) {
            return;
        }
        finished = true;

        if (xhr.status !== 200) {
            if (xhr.status === 429) {
                callback(tr("MyMemory daily quota exceeded. Add an optional email in settings or try again tomorrow."), false);
            } else {
                callback(tr("MyMemory translation error: HTTP %1", xhr.status), false);
            }
            return;
        }

        try {
            var response = JSON.parse(xhr.responseText);
            var status = Number(response.responseStatus);
            if (response.quotaFinished === true) {
                callback(response.responseDetails || tr("MyMemory daily quota exceeded."), false);
                return;
            }
            if (!isNaN(status) && status !== 200) {
                callback(tr("MyMemory error (%1): %2", status, response.responseDetails || tr("unexpected response.")), false);
                return;
            }
            if (response.responseData && typeof response.responseData.translatedText === "string" &&
                response.responseData.translatedText.length > 0) {
                callback(response.responseData.translatedText, true);
                return;
            }
            callback(tr("MyMemory translation error: unexpected response."), false);
        } catch (error) {
            callback(tr("MyMemory translation error: invalid response."), false);
        }
    };
    xhr.onerror = function() {
        if (!finished) {
            finished = true;
            callback(tr("MyMemory translation error: network failure."), false);
        }
    };
    xhr.send();
}

function translateDeepL(text, fromLanguage, toLanguage, apiKey, options, callback) {
    var opts = options || {};
    var tr = typeof opts.tr === "function" ? opts.tr : defaultTr;
    var trimmedKey = (apiKey || "").trim();
    if (!trimmedKey) {
        callback(tr("DeepL API key not set in configuration."), false);
        return;
    }

    var sourceCode = deepLLanguageCode(fromLanguage, false);
    var targetCode = deepLLanguageCode(toLanguage, true);
    if (!sourceCode || !targetCode) {
        callback(tr("The selected language is not supported by DeepL."), false);
        return;
    }
    if (fromLanguage === toLanguage) {
        callback(text, true);
        return;
    }

    var createXhr = opts.createXhr || function() { return new XMLHttpRequest(); };
    var url = deepLEndpoint(trimmedKey);
    var payload = {
        text: [text],
        source_lang: sourceCode,
        target_lang: targetCode
    };

    var xhr = createXhr();
    var finished = false;
    xhr.open("POST", url);
    xhr.setRequestHeader("Authorization", "DeepL-Auth-Key " + trimmedKey);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== 4 || finished) {
            return;
        }
        finished = true;

        if (xhr.status === 200) {
            try {
                var response = JSON.parse(xhr.responseText);
                if (response.translations && response.translations.length > 0 &&
                    typeof response.translations[0].text === "string") {
                    callback(response.translations[0].text, true);
                    return;
                }
                callback(tr("DeepL translation error: unexpected response."), false);
            } catch (error) {
                callback(tr("DeepL translation error: invalid response."), false);
            }
            return;
        }

        if (xhr.status === 403) {
            callback(tr("DeepL authentication failed (HTTP 403). Check your API key."), false);
        } else if (xhr.status === 456) {
            callback(tr("DeepL character quota exceeded (HTTP 456)."), false);
        } else if (xhr.status === 429) {
            callback(tr("DeepL rate limit exceeded (HTTP 429). Try again shortly."), false);
        } else {
            callback(tr("DeepL translation error: HTTP %1", xhr.status), false);
        }
    };
    xhr.onerror = function() {
        if (!finished) {
            finished = true;
            callback(tr("DeepL translation error: network failure."), false);
        }
    };
    xhr.send(JSON.stringify(payload));
}
