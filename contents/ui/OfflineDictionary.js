.pragma library

var supportedLanguages = [
    "English",
    "Spanish",
    "German",
    "French",
    "Italian",
    "Japanese",
    "Chinese (Mandarin)",
    "Chinese (Cantonese)",
    "Russian",
    "Portuguese (Brazil)"
];

var languageCodes = {
    "English": "en",
    "Spanish": "es",
    "German": "de",
    "French": "fr",
    "Italian": "it",
    "Japanese": "ja",
    "Chinese (Mandarin)": "zh",
    "Chinese (Cantonese)": "zh",
    "Russian": "ru",
    "Portuguese (Brazil)": "pt"
};

var directLanguages = ["en", "es", "de", "fr", "it", "pt"];

function dictionaryUrl(dictionaryName) {
    return "https://dl.fbaipublicfiles.com/arrival/dictionaries/" +
        encodeURIComponent(dictionaryName) + ".0-5000.txt";
}

function requiredDictionaries(fromLanguage, toLanguage) {
    var fromCode = languageCodes[fromLanguage];
    var toCode = languageCodes[toLanguage];
    if (!fromCode || !toCode) {
        return { ok: false, error: "The selected language is not supported by the offline dictionary." };
    }

    if (fromCode === toCode) {
        return { ok: true, fromCode: fromCode, toCode: toCode, names: [] };
    }

    if (fromCode === "en" || toCode === "en" ||
        (directLanguages.indexOf(fromCode) >= 0 && directLanguages.indexOf(toCode) >= 0)) {
        return {
            ok: true,
            fromCode: fromCode,
            toCode: toCode,
            names: [fromCode + "-" + toCode]
        };
    }

    return {
        ok: true,
        fromCode: fromCode,
        toCode: toCode,
        names: [fromCode + "-en", "en-" + toCode]
    };
}

function parseCache(rawJson) {
    try {
        var cache = JSON.parse(rawJson || "{}");
        if (!cache || typeof cache !== "object" || cache instanceof Array) {
            throw new Error("Invalid dictionary cache");
        }
        return { ok: true, cache: cache };
    } catch (error) {
        return {
            ok: false,
            error: "The saved offline dictionary cache is invalid. Re-download the dictionary."
        };
    }
}

function parseDictionary(text) {
    if (typeof text !== "string" || text.length === 0) {
        return { ok: false, error: "The downloaded dictionary is empty or invalid." };
    }

    var entries = Object.create(null);
    var lines = text.split(/\r?\n/);
    var count = 0;
    var maxTermLength = 0;

    for (var i = 0; i < lines.length; i++) {
        var columns = lines[i].trim().split(/\s+/);
        if (columns.length < 2) {
            continue;
        }

        var source = columns[0].toLowerCase();
        var target = columns.slice(1).join(" ");
        if (!Object.prototype.hasOwnProperty.call(entries, source)) {
            entries[source] = target;
            maxTermLength = Math.max(maxTermLength, source.length);
        } else if (entries[source].toLowerCase() === source && target.toLowerCase() !== source) {
            entries[source] = target;
        }
        count++;
    }

    if (count === 0) {
        return { ok: false, error: "The downloaded dictionary contains no usable entries." };
    }

    return { ok: true, entries: entries, count: count, maxTermLength: maxTermLength };
}

function listDownloadedDictionaries(rawJson) {
    var parsed = parseCache(rawJson);
    if (!parsed.ok) {
        return [];
    }

    var names = [];
    for (var key in parsed.cache) {
        if (Object.prototype.hasOwnProperty.call(parsed.cache, key) &&
            typeof parsed.cache[key] === "string" &&
            parsed.cache[key].length > 0) {
            names.push(key);
        }
    }
    names.sort();
    return names;
}

function downloadPair(fromLanguage, toLanguage, rawCacheJson, options, callbacks) {
    var opts = options || {};
    var cbs = callbacks || {};
    var onProgress = cbs.onProgress || function() {};
    var onComplete = cbs.onComplete || function() {};
    var createXhr = opts.createXhr || function() { return new XMLHttpRequest(); };
    var minEntries = typeof opts.minEntries === "number" ? opts.minEntries : 100;

    var forwardPlan = requiredDictionaries(fromLanguage, toLanguage);
    if (!forwardPlan.ok) {
        onComplete({ ok: false, message: forwardPlan.error });
        return;
    }
    if (forwardPlan.fromCode === forwardPlan.toCode) {
        var sameMessage = fromLanguage === toLanguage
            ? "These languages are identical; no dictionary download is needed."
            : "The available Chinese dictionary does not distinguish Mandarin from Cantonese.";
        onComplete({ ok: false, message: sameMessage });
        return;
    }

    var neededNames = [];
    function addNeeded(list) {
        for (var idx = 0; idx < list.length; idx++) {
            if (neededNames.indexOf(list[idx]) < 0) {
                neededNames.push(list[idx]);
            }
        }
    }

    addNeeded(forwardPlan.names);
    if (opts.bidirectional) {
        var reversePlan = requiredDictionaries(toLanguage, fromLanguage);
        if (reversePlan.ok) {
            addNeeded(reversePlan.names);
        }
    }

    var parsedCache = parseCache(rawCacheJson);
    var cache = parsedCache.ok ? parsedCache.cache : {};

    var missing = [];
    for (var i = 0; i < neededNames.length; i++) {
        var dictName = neededNames[i];
        var savedDictionary = parseDictionary(cache[dictName]);
        if (!savedDictionary.ok) {
            missing.push(dictName);
        }
    }

    if (missing.length === 0) {
        onComplete({
            ok: true,
            alreadyDownloaded: true,
            downloadedNames: [],
            cacheJson: JSON.stringify(cache),
            message: "Dictionary is already downloaded and ready for offline use."
        });
        return;
    }

    onProgress("Connecting to the dictionary source…");
    var downloaded = {};
    var downloadedNames = [];
    var dictionaryIndex = 0;

    function downloadNext() {
        if (dictionaryIndex >= missing.length) {
            for (var name in downloaded) {
                if (Object.prototype.hasOwnProperty.call(downloaded, name)) {
                    cache[name] = downloaded[name];
                }
            }
            onComplete({
                ok: true,
                alreadyDownloaded: false,
                downloadedNames: downloadedNames,
                cacheJson: JSON.stringify(cache),
                message: "Downloaded " + downloadedNames.join(", ") + "."
            });
            return;
        }

        var currentName = missing[dictionaryIndex++];
        onProgress("Downloading " + currentName + " (" + dictionaryIndex + "/" + missing.length + ")…");
        var xhr = createXhr();
        var finished = false;
        xhr.open("GET", dictionaryUrl(currentName));
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4 || finished) {
                return;
            }
            finished = true;
            if (xhr.status < 200 || xhr.status >= 300) {
                onComplete({
                    ok: false,
                    message: "Dictionary download failed for " + currentName + " (HTTP " + xhr.status + "). Check the connection and try again."
                });
                return;
            }

            var parsedDictionary = parseDictionary(xhr.responseText);
            if (!parsedDictionary.ok) {
                onComplete({ ok: false, message: parsedDictionary.error });
                return;
            }
            if (parsedDictionary.count < minEntries) {
                onComplete({ ok: false, message: "The downloaded file did not contain a complete dictionary." });
                return;
            }

            downloaded[currentName] = xhr.responseText;
            downloadedNames.push(currentName);
            onProgress("Downloaded " + currentName + ".");
            downloadNext();
        };
        xhr.onerror = function() {
            if (!finished) {
                finished = true;
                onComplete({
                    ok: false,
                    message: "Dictionary download failed because of a network error."
                });
            }
        };
        xhr.send();
    }

    downloadNext();
}

function translate(text, fromLanguage, toLanguage, cachedDictionaries) {
    var plan = requiredDictionaries(fromLanguage, toLanguage);
    if (!plan.ok) {
        return plan;
    }
    if (fromLanguage === toLanguage) {
        return { ok: true, text: text };
    }
    if (plan.fromCode === plan.toCode) {
        return {
            ok: false,
            error: "The downloaded Chinese dictionary does not distinguish Mandarin from Cantonese."
        };
    }

    var parsed = Object.create(null);
    for (var i = 0; i < plan.names.length; i++) {
        var name = plan.names[i];
        if (!cachedDictionaries || typeof cachedDictionaries[name] !== "string") {
            return {
                ok: false,
                error: "The offline dictionary is not downloaded. Connect to the internet and download the dictionary for this language pair first."
            };
        }

        parsed[name] = parseDictionary(cachedDictionaries[name]);
        if (!parsed[name].ok) {
            return {
                ok: false,
                error: "The saved offline dictionary is invalid. Download it again while connected to the internet."
            };
        }
    }

    var direct = plan.names.length === 1 ? parsed[plan.names[0]] : null;
    var sourceToEnglish = plan.names.length === 2 ? parsed[plan.names[0]] : null;
    var englishToTarget = plan.names.length === 2 ? parsed[plan.names[1]] : null;

    function lookup(word) {
        var normalized = word.toLowerCase();
        var translation;
        if (direct) {
            translation = direct.entries[normalized];
        } else {
            var englishWord = sourceToEnglish.entries[normalized];
            translation = englishWord
                ? englishToTarget.entries[englishWord.toLowerCase()]
                : null;
        }

        if (!translation) {
            return null;
        }
        if (word.length > 0 && word.charAt(0) !== word.charAt(0).toLowerCase()) {
            translation = translation.charAt(0).toUpperCase() + translation.substring(1);
        }
        return translation;
    }

    function translateCjkToken(token) {
        var output = "";
        var offset = 0;
        var matchedAny = false;
        var maxLength = direct
            ? direct.maxTermLength
            : sourceToEnglish.maxTermLength;

        while (offset < token.length) {
            var match = null;
            var matchLength = Math.min(maxLength, token.length - offset);
            for (var length = matchLength; length > 0; length--) {
                var candidate = token.substring(offset, offset + length);
                var translated = lookup(candidate);
                if (translated) {
                    match = translated;
                    matchLength = length;
                    break;
                }
            }

            if (match) {
                output += match;
                offset += matchLength;
                matchedAny = true;
            } else {
                output += token.charAt(offset);
                offset++;
            }
        }
        return { text: output, matched: matchedAny };
    }

    var wordPattern = /[A-Za-z0-9_\u00c0-\u02ff\u0300-\u036f\u0370-\u052f\u1e00-\u1eff\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]+|[^A-Za-z0-9_\u00c0-\u02ff\u0300-\u036f\u0370-\u052f\u1e00-\u1eff\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]+/g;
    var isWordPattern = /^[A-Za-z0-9_\u00c0-\u02ff\u0300-\u036f\u0370-\u052f\u1e00-\u1eff\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]+$/;
    var tokens = text.match(wordPattern) || [text];
    var translatedText = "";
    var useCjkSegmentation = plan.fromCode === "ja" || plan.fromCode === "zh";
    var totalWords = 0;
    var matchedWords = 0;

    for (var tokenIndex = 0; tokenIndex < tokens.length; tokenIndex++) {
        var token = tokens[tokenIndex];
        if (!isWordPattern.test(token)) {
            translatedText += token;
        } else {
            totalWords++;
            if (useCjkSegmentation) {
                var cjkResult = translateCjkToken(token);
                translatedText += cjkResult.text;
                if (cjkResult.matched) {
                    matchedWords++;
                }
            } else {
                var translatedWord = lookup(token);
                if (translatedWord) {
                    translatedText += translatedWord;
                    matchedWords++;
                } else {
                    translatedText += token;
                }
            }
        }
    }

    return {
        ok: true,
        text: translatedText,
        matchedWords: matchedWords,
        totalWords: totalWords
    };
}
