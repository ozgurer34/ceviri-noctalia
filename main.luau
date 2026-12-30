-- Çeviri - Noctalia Plugin
-- Noctalia v5.8.0 / plugin_api 42

local MAX_CHUNK_BYTES = 900
local LINES_PER_LABEL = 100

local inputText = ""
local resultText = ""
local statusText = "Hazır"

local targetLang = "tr"
local detectedLang = nil

local isTranslating = false
local inputRevision = 0
local translationRunId = 0

local chunks = {}
local separators = {}
local translatedParts = {}

local render
local startTranslation
local translateChunk

-- Desteklenen dil isimleri
local LANGUAGES = {
    en = "İngilizce",
    tr = "Türkçe",
    ru = "Rusça",
    de = "Almanca",
    fr = "Fransızca",
    es = "İspanyolca",
    it = "İtalyanca",
    pt = "Portekizce",
    nl = "Felemenkçe",
    pl = "Lehçe",
    uk = "Ukraynaca",
    ar = "Arapça",
    ja = "Japonca",
    ko = "Korece",
    zh = "Çince",
    hi = "Hintçe",
    el = "Yunanca",
    sv = "İsveççe",
    fi = "Fince",
    da = "Danca",
    no = "Norveççe",
    cs = "Çekçe",
    ro = "Romence",
    hu = "Macarca",
    fa = "Farsça",
    he = "İbranice",
    th = "Tayca",
    vi = "Vietnamca",
    id = "Endonezce",
    ms = "Malayca",
    bn = "Bengalce",
    ur = "Urduca",
}

local function languageName(code)
    if not code or code == "" then
        return "Bilinmiyor"
    end

    local normalized = string.lower(tostring(code))
    local baseCode = normalized:match("^([a-z]+)") or normalized

    return LANGUAGES[normalized]
        or LANGUAGES[baseCode]
        or normalized
end

-- UTF-8 karakterlerini bozmadan metni parçalara ayır.
local function isWhitespaceByte(byte)
    return byte == 32
        or byte == 9
        or byte == 10
        or byte == 13
end

local function splitText(text, maxBytes)
    local resultChunks = {}
    local resultSeparators = {}
    local startPos = 1

    while startPos <= #text do
        local endPos = math.min(
            startPos + maxBytes - 1,
            #text
        )

        if endPos == #text then
            table.insert(
                resultChunks,
                string.sub(text, startPos, endPos)
            )
            break
        end

        local minBreak = startPos + math.floor(maxBytes * 0.55)
        local cutPos = nil

        -- Önce satır sonlarını ara.
        for i = endPos, minBreak, -1 do
            local byte = string.byte(text, i)

            if byte == 10 or byte == 13 then
                cutPos = i
                break
            end
        end

        -- Satır sonu bulunamazsa boşluk ara.
        if not cutPos then
            for i = endPos, minBreak, -1 do
                if isWhitespaceByte(string.byte(text, i)) then
                    cutPos = i
                    break
                end
            end
        end

        if cutPos then
            local separatorEnd = cutPos

            while separatorEnd <= #text
                and isWhitespaceByte(
                    string.byte(text, separatorEnd)
                ) do
                separatorEnd = separatorEnd + 1
            end

            table.insert(
                resultChunks,
                string.sub(text, startPos, cutPos - 1)
            )

            table.insert(
                resultSeparators,
                string.sub(text, cutPos, separatorEnd - 1)
            )

            startPos = separatorEnd
        else
            -- UTF-8 karakterinin ortasından bölme.
            local safeEnd = endPos

            while safeEnd > startPos do
                local nextByte = string.byte(text, safeEnd + 1)

                if nextByte
                    and nextByte >= 128
                    and nextByte <= 191 then
                    safeEnd = safeEnd - 1
                else
                    break
                end
            end

            table.insert(
                resultChunks,
                string.sub(text, startPos, safeEnd)
            )

            table.insert(resultSeparators, "")
            startPos = safeEnd + 1
        end
    end

    return resultChunks, resultSeparators
end

-- Sonucu satır yapısını koruyarak etiketlere böl.
-- (Tek bir etiket en fazla 500 görsel satır çizer.)
local function resultLabels(text)
    local normalized = text
        :gsub("\r\n", "\n")
        :gsub("\r", "\n")

    local lines = string.split(normalized, "\n")
    local labels = {}

    for i = 1, #lines, LINES_PER_LABEL do
        local last = math.min(i + LINES_PER_LABEL - 1, #lines)

        table.insert(labels, ui.label({
            key = "result-lines-" .. i,
            text = table.concat(lines, "\n", i, last),
            fontSize = 12,
        }))
    end

    return labels
end

-- Çeviri parçalarını birleştir.
local function assembleResult()
    local output = {}

    for i, part in ipairs(translatedParts) do
        table.insert(output, part)

        if separators[i] then
            table.insert(output, separators[i])
        end
    end

    return table.concat(output)
end

-- Panodan metin al.
local function pasteFromClipboard()
    if isTranslating then
        return
    end

    local clipboard = noctalia.clipboardText()

    if not clipboard or clipboard == "" then
        statusText = "Pano boş."
        render()
        return
    end

    inputText = clipboard
    inputRevision = inputRevision + 1

    resultText = ""
    detectedLang = nil
    statusText = "Metin panodan alındı."

    render()
end

-- Giriş ve sonuç alanlarını temizle.
local function clearAll()
    if isTranslating then
        return
    end

    inputText = ""
    resultText = ""
    detectedLang = nil

    inputRevision = inputRevision + 1

    translatedParts = {}
    chunks = {}
    separators = {}

    statusText = "Alanlar temizlendi."

    render()
end

-- Sonucu panoya kopyala.
local function copyResult()
    if resultText == "" then
        return
    end

    noctalia.copyToClipboard(
        resultText,
        "text/plain"
    )

    statusText = "Sonuç panoya kopyalandı."

    render()
end

-- Arayüz
render = function()
    local direction = targetLang == "tr"
        and "EN → TR"
        or "TR → EN"

    local sourceName = detectedLang
        and languageName(detectedLang)
        or "Otomatik algılama"

    local targetName = languageName(targetLang)

    local displayResult = resultText

    if displayResult == "" then
        displayResult = "Çeviri sonucu burada görünecek."
    end

    panel.render(
        ui.column({
            -- Panelin sınırlı yüksekliğini aşağıya aktarır.
            flexGrow = 1,
            gap = 7,
            padding = 8,
        }, {

            -- Başlık ve yön seçimi
            ui.row({
                gap = 7,
                align = "center",
            }, {
                ui.label({
                    text = "Çeviri",
                    fontSize = 16,
                    fontWeight = "bold",
                }),

                ui.spacer({
                    flexGrow = 1,
                }),

                ui.button({
                    text = direction,
                    variant = "secondary",
                    controlSize = "sm",
                    fontSize = 11,
                    enabled = not isTranslating,

                    tooltip = "Çeviri yönünü değiştir",

                    onClick = function()
                        targetLang = targetLang == "tr"
                            and "en"
                            or "tr"

                        detectedLang = nil
                        resultText = ""

                        statusText = "Yön değiştirildi."

                        render()
                    end,
                }),
            }),

            -- Kaynak metin
            ui.input({
                key = "source-" .. tostring(inputRevision),
                value = inputText,

                placeholder = "Metin yazın veya yapıştırın...",
                multiline = true,
                height = 100,
                fontSize = 12,
                enabled = not isTranslating,

                onChange = function(value)
                    inputText = value
                end,
            }),

            -- Yapıştır, temizle ve çevir
            ui.row({
                gap = 6,
                align = "center",
            }, {
                ui.button({
                    text = "Yapıştır",
                    variant = "secondary",
                    controlSize = "sm",
                    fontSize = 11,
                    enabled = not isTranslating,

                    onClick = function()
                        pasteFromClipboard()
                    end,
                }),

                ui.button({
                    text = "Temizle",
                    variant = "ghost",
                    controlSize = "sm",
                    fontSize = 11,
                    enabled = not isTranslating,

                    onClick = function()
                        clearAll()
                    end,
                }),

                ui.spacer({
                    flexGrow = 1,
                }),

                ui.button({
                    text = isTranslating
                        and "Çevriliyor..."
                        or "Çevir",

                    variant = "primary",
                    controlSize = "sm",
                    fontSize = 11,
                    enabled = not isTranslating,

                    onClick = function()
                        startTranslation()
                    end,
                }),
            }),

            ui.separator({
                color = "#303b4c",
                thickness = 1,
            }),

            -- Sonuç başlığı, dil bilgisi ve kopyalama
            ui.row({
                gap = 5,
                align = "center",
            }, {
                ui.label({
                    text = "Sonuç",
                    fontSize = 12,
                    fontWeight = "bold",
                }),

                ui.spacer({
                    flexGrow = 1,
                }),

                ui.label({
                    text = sourceName .. " → " .. targetName,
                    fontSize = 10,
                    color = "secondary",
                }),

                ui.button({
                    text = "Kopyala",
                    variant = "ghost",
                    controlSize = "sm",
                    fontSize = 10,
                    enabled = resultText ~= "",

                    onClick = function()
                        copyResult()
                    end,
                }),
            }),

            -- Sonuç alanı: ui.scroll minHeight desteklemediği için
            -- en küçük yükseklik sarmalayıcı sütunda.
            ui.column({
                flexGrow = 1,
                minHeight = 110,
            }, {
                ui.scroll({
                    -- Yeni çeviride kaydırma en üstten başlar.
                    key = "result-" .. tostring(translationRunId),
                    flexGrow = 1,

                    padding = 8,
                    fill = "#191f2a",
                    radius = 7,
                    border = "#303b4c",
                    borderWidth = 1,
                }, resultLabels(displayResult)),
            }),

            -- Durum bilgisi
            ui.label({
                text = statusText,
                fontSize = 10,
                color = "secondary",
                maxLines = 1,
            }),
        })
    )
end

-- Tek bir metin parçasını Google Translate'e gönder.
translateChunk = function(runId, index)
    if runId ~= translationRunId then
        return
    end

    local text = chunks[index]

    local url =
        "https://translate.googleapis.com/translate_a/single"
        .. "?client=dict-chrome-ex"
        .. "&sl=auto"
        .. "&tl=" .. noctalia.string.urlEncode(targetLang)
        .. "&dt=t"
        .. "&q=" .. noctalia.string.urlEncode(text)

    local accepted = noctalia.http({
        url = url,
        method = "GET",
        follow_redirects = true,

        headers = {
            "Accept: application/json",
            "User-Agent: Mozilla/5.0",
        },
    }, function(response)

        if runId ~= translationRunId then
            return
        end

        local function fail(message)
            isTranslating = false
            resultText = assembleResult()
            statusText = message
            render()
        end

        if not response.ok or response.status ~= 200 then
            fail(
                "Bağlantı hatası. HTTP: "
                .. tostring(response.status)
            )
            return
        end

        local decoded = noctalia.json.decode(response.body)

        if type(decoded) ~= "table"
            or type(decoded[1]) ~= "table" then

            fail("Geçerli çeviri sonucu alınamadı.")
            return
        end

        local parts = {}

        for _, segment in ipairs(decoded[1]) do
            if type(segment) == "table"
                and type(segment[1]) == "string" then

                table.insert(parts, segment[1])
            end
        end

        local translatedPart = table.concat(parts)

        if translatedPart == "" then
            fail("Çeviri sonucu boş döndü.")
            return
        end

        if index == 1 then
            detectedLang = tostring(
                decoded[3] or "bilinmiyor"
            )
        end

        table.insert(translatedParts, translatedPart)

        resultText = assembleResult()

        if index < #chunks then
            local nextIndex = index + 1

            statusText = "Çevriliyor... "
                .. nextIndex .. "/" .. #chunks

            render()

            translateChunk(runId, nextIndex)
        else
            isTranslating = false

            statusText = "Tamamlandı · "
                .. #chunks .. " parça"

            render()
        end
    end)

    if not accepted then
        isTranslating = false
        resultText = assembleResult()
        statusText = "HTTP isteği başlatılamadı."
        render()
    end
end

-- Yeni çeviriyi başlat.
startTranslation = function()
    if isTranslating then
        return
    end

    local text = noctalia.string.trim(inputText)

    if text == "" then
        statusText = "Önce metin girin."
        render()
        return
    end

    chunks, separators = splitText(
        text,
        MAX_CHUNK_BYTES
    )

    translatedParts = {}

    resultText = ""
    detectedLang = nil

    translationRunId = translationRunId + 1
    isTranslating = true

    statusText = #chunks > 1
        and ("Metin " .. #chunks .. " parçaya ayrıldı.")
        or "Çeviri başlatılıyor..."

    render()

    translateChunk(translationRunId, 1)
end

-- Panel açıldığında arayüzü göster.
function onOpen(context)
    render()
end
