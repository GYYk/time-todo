import Foundation

public struct ParsedSpeechCommand: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case create
        case undo
    }

    public var action: Action
    public var title: String
    public var urgency: TaskUrgency
    public var startsAt: Date
    public var endsAt: Date?
    public var locationHint: String?
    public var hasExplicitDate: Bool

    public init(
        action: Action,
        title: String = "",
        urgency: TaskUrgency = .normal,
        startsAt: Date = Date(),
        endsAt: Date? = nil,
        locationHint: String? = nil,
        hasExplicitDate: Bool = false
    ) {
        self.action = action
        self.title = title
        self.urgency = urgency
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.locationHint = locationHint
        self.hasExplicitDate = hasExplicitDate
    }
}

public enum TaskSpeechParser {
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> ParsedSpeechCommand {
        let normalized = normalizeSpokenText(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if normalized.contains("撤销") || normalized.localizedCaseInsensitiveContains("undo") {
            return ParsedSpeechCommand(action: .undo)
        }

        var urgency: TaskUrgency = .normal
        if normalized.contains("非常紧急") || normalized.contains("最高") || normalized.contains("立刻") {
            urgency = .critical
        } else if normalized.contains("紧急") || normalized.contains("重要") {
            urgency = .high
        } else if normalized.contains("不急") || normalized.contains("低优先级") {
            urgency = .low
        }

        let dateResult = inferredDate(from: normalized, now: now, calendar: calendar)
        let locationResult = extractLocationHint(from: normalized)
        let title = cleanedTitle(from: normalized, locationRange: locationResult.range)

        return ParsedSpeechCommand(
            action: .create,
            title: title.isEmpty ? normalized : title,
            urgency: urgency,
            startsAt: dateResult.date,
            endsAt: dateResult.endDate,
            locationHint: locationResult.location,
            hasExplicitDate: dateResult.isExplicit
        )
    }

    public static func shouldAutoResolveLocation(_ location: String) -> Bool {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let indoorWords = ["楼", "教室", "会议室", "实验室", "宿舍", "食堂", "考场", "办公室", "大厅"]
        if indoorWords.contains(where: { trimmed.contains($0) }) {
            return false
        }

        if trimmed.range(of: #"^[A-Za-zＡ-Ｚａ-ｚ][0-9]{1,4}$"#, options: .regularExpression) != nil {
            return false
        }

        return true
    }

    private static func inferredDate(from text: String, now: Date, calendar: Calendar) -> (date: Date, endDate: Date?, isExplicit: Bool) {
        let baseDay = inferredDay(from: text, now: now, calendar: calendar)
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: baseDay.date)

        if let dateRange = extractDateRange(from: text, now: now, calendar: calendar) {
            return (dateRange.start, dateRange.end, true)
        }

        if let timeRange = extractTimeRange(from: text) {
            components.hour = timeRange.start.hour
            components.minute = timeRange.start.minute
            let startDate = calendar.date(from: components) ?? now
            var endComponents = components
            endComponents.hour = timeRange.end.hour
            endComponents.minute = timeRange.end.minute
            var endDate = calendar.date(from: endComponents) ?? startDate.addingTimeInterval(30 * 60)
            if endDate <= startDate {
                endDate = calendar.date(byAdding: .day, value: 1, to: endDate) ?? startDate.addingTimeInterval(30 * 60)
            }
            return (startDate, endDate, true)
        }

        if let time = extractTime(from: text) {
            components.hour = time.hour
            components.minute = time.minute
            return (calendar.date(from: components) ?? now, nil, true)
        }

        if baseDay.isExplicit {
            components.hour = 9
            components.minute = 0
            return (calendar.date(from: components) ?? now, nil, true)
        }

        return (roundedHour(now.addingTimeInterval(60 * 60), calendar: calendar), nil, false)
    }

    private static func roundedHour(_ date: Date, calendar: Calendar) -> Date {
        let next = calendar.date(byAdding: .hour, value: 1, to: date) ?? date
        var components = calendar.dateComponents([.year, .month, .day, .hour], from: next)
        components.minute = 0
        return calendar.date(from: components) ?? date
    }

    private static func inferredDay(from text: String, now: Date, calendar: Calendar) -> (date: Date, isExplicit: Bool) {
        if let monthDay = extractMonthDay(from: text, now: now, calendar: calendar) {
            return (monthDay, true)
        }

        if text.contains("今天") {
            return (now, true)
        }
        if text.contains("明天") {
            return (calendar.date(byAdding: .day, value: 1, to: now) ?? now, true)
        }
        if text.contains("后天") {
            return (calendar.date(byAdding: .day, value: 2, to: now) ?? now, true)
        }

        if let weekday = extractWeekday(from: text) {
            let today = calendar.component(.weekday, from: now)
            var offset = weekday - today
            if offset <= 0 || text.contains("下周") {
                offset += 7
            }
            return (calendar.date(byAdding: .day, value: offset, to: now) ?? now, true)
        }

        return (now, false)
    }

    private static func extractMonthDay(from text: String, now: Date, calendar: Calendar) -> Date? {
        let number = #"([0-9零一二两三四五六七八九十]{1,3})"#
        let pattern = number + #"\s*月\s*"# + number + #"\s*(日|号)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let monthRange = Range(match.range(at: 1), in: text),
              let dayRange = Range(match.range(at: 2), in: text),
              let month = parseNumber(String(text[monthRange])),
              let day = parseNumber(String(text[dayRange])),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }

        var components = calendar.dateComponents([.year], from: now)
        components.month = month
        components.day = day
        let candidate = calendar.date(from: components)
        if let candidate, candidate < calendar.startOfDay(for: now) {
            components.year = (components.year ?? calendar.component(.year, from: now)) + 1
            return calendar.date(from: components)
        }
        return candidate
    }

    private static func extractDateRange(from text: String, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        let number = #"([0-9零一二两三四五六七八九十]{1,3})"#
        let pattern = number + #"\s*月\s*"# + number + #"\s*(日|号)?\s*(到|至|-|—|~|～)\s*(?:"# + number + #"\s*月\s*)?"# + number + #"\s*(日|号)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let startMonthRange = Range(match.range(at: 1), in: text),
              let startDayRange = Range(match.range(at: 2), in: text),
              let endDayRange = Range(match.range(at: 6), in: text),
              let startMonth = parseNumber(String(text[startMonthRange])),
              let startDay = parseNumber(String(text[startDayRange])),
              let endDay = parseNumber(String(text[endDayRange])) else {
            return nil
        }

        let endMonth: Int
        if let endMonthRange = Range(match.range(at: 5), in: text),
           let parsedEndMonth = parseNumber(String(text[endMonthRange])) {
            endMonth = parsedEndMonth
        } else {
            endMonth = startMonth
        }

        guard (1...12).contains(startMonth), (1...12).contains(endMonth),
              (1...31).contains(startDay), (1...31).contains(endDay) else {
            return nil
        }

        var startComponents = calendar.dateComponents([.year], from: now)
        startComponents.month = startMonth
        startComponents.day = startDay
        startComponents.hour = 9
        startComponents.minute = 0

        var endComponents = calendar.dateComponents([.year], from: now)
        endComponents.month = endMonth
        endComponents.day = endDay
        endComponents.hour = 23
        endComponents.minute = 59

        guard var start = calendar.date(from: startComponents),
              var end = calendar.date(from: endComponents) else {
            return nil
        }

        if start < calendar.startOfDay(for: now) {
            start = calendar.date(byAdding: .year, value: 1, to: start) ?? start
            end = calendar.date(byAdding: .year, value: 1, to: end) ?? end
        }
        if end <= start {
            end = calendar.date(byAdding: .year, value: 1, to: end) ?? end
        }
        return (start, end)
    }

    private static func extractWeekday(from text: String) -> Int? {
        let map: [(String, Int)] = [
            ("周日", 1), ("星期日", 1), ("礼拜日", 1), ("周天", 1), ("星期天", 1), ("礼拜天", 1),
            ("周一", 2), ("星期一", 2), ("礼拜一", 2),
            ("周二", 3), ("星期二", 3), ("礼拜二", 3),
            ("周三", 4), ("星期三", 4), ("礼拜三", 4),
            ("周四", 5), ("星期四", 5), ("礼拜四", 5),
            ("周五", 6), ("星期五", 6), ("礼拜五", 6),
            ("周六", 7), ("星期六", 7), ("礼拜六", 7)
        ]
        return map.first { text.contains($0.0) }?.1
    }

    private static func extractTime(from text: String) -> (hour: Int, minute: Int)? {
        let number = #"([0-9零一二两三四五六七八九十]{1,3})"#

        if let colonTime = extractTimeWithRegex(number + #"\s*[:：]\s*"# + number, from: text) {
            return normalizeTime(hour: colonTime.hour, minute: colonTime.minute, text: text)
        }

        if let halfTime = extractTimeWithRegex(number + #"\s*点\s*半"#, from: text) {
            return normalizeTime(hour: halfTime.hour, minute: 30, text: text)
        }

        if let minuteTime = extractTimeWithRegex(number + #"\s*点\s*"# + number + #"\s*分?"#, from: text) {
            return normalizeTime(hour: minuteTime.hour, minute: minuteTime.minute, text: text)
        }

        if let hourTime = extractTimeWithRegex(number + #"\s*点"#, from: text) {
            return normalizeTime(hour: hourTime.hour, minute: 0, text: text)
        }

        return nil
    }

    private static func extractTimeRange(from text: String) -> (start: (hour: Int, minute: Int), end: (hour: Int, minute: Int))? {
        let separators = ["到", "至", "-", "—", "~", "～"]
        for separator in separators {
            guard let separatorRange = text.range(of: separator) else { continue }
            let before = String(text[..<separatorRange.lowerBound])
            let after = String(text[separatorRange.upperBound...])
            guard let start = extractTime(from: before),
                  let end = extractTime(from: after) else {
                continue
            }
            return (start, end)
        }
        return nil
    }

    private static func extractTimeWithRegex(_ pattern: String, from text: String) -> (hour: Int, minute: Int)? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let hourRange = Range(match.range(at: 1), in: text),
              let hour = parseNumber(String(text[hourRange])),
              (0...23).contains(hour) else {
            return nil
        }

        if match.numberOfRanges > 2,
           let minuteRange = Range(match.range(at: 2), in: text),
           let minute = parseNumber(String(text[minuteRange])),
           (0...59).contains(minute) {
            return (hour, minute)
        }

        return (hour, 0)
    }

    private static func normalizeTime(hour: Int, minute: Int, text: String) -> (hour: Int, minute: Int) {
        var normalizedHour = hour
        if hour < 12, text.contains("下午") || text.contains("晚上") || text.contains("傍晚") {
            normalizedHour += 12
        }
        if hour == 12, text.contains("凌晨") {
            normalizedHour = 0
        }
        return (min(normalizedHour, 23), minute)
    }

    private static func parseNumber(_ text: String) -> Int? {
        if let value = Int(text) {
            return value
        }

        let digits: [Character: Int] = [
            "零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
            "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
        ]

        if text == "十" { return 10 }
        if text.hasPrefix("十") {
            let tail = text.dropFirst()
            return 10 + (tail.first.flatMap { digits[$0] } ?? 0)
        }
        if text.contains("十") {
            let parts = text.split(separator: "十", omittingEmptySubsequences: false)
            guard let first = parts.first?.first, let tens = digits[first] else { return nil }
            let ones = parts.dropFirst().first?.first.flatMap { digits[$0] } ?? 0
            return tens * 10 + ones
        }
        if text.count == 1, let first = text.first {
            return digits[first]
        }

        return nil
    }

    private static func extractLocationHint(from text: String) -> (location: String?, range: Range<String.Index>?) {
        let textWithoutDateRanges = text.replacingOccurrences(
            of: #"[0-9零一二两三四五六七八九十]{1,3}\s*月\s*[0-9零一二两三四五六七八九十]{1,3}\s*(日|号)?\s*(到|至|-|—|~|～)\s*([0-9零一二两三四五六七八九十]{1,3}\s*月\s*)?[0-9零一二两三四五六七八九十]{1,3}\s*(日|号)?"#,
            with: "",
            options: .regularExpression
        )
        if textWithoutDateRanges != text {
            let result = extractLocationHint(from: textWithoutDateRanges)
            return (result.location, nil)
        }

        let markers = ["地点在", "位置在", "在", "去", "到"]
        let stopWords = [
            "提醒我", "取快递", "处理", "开会", "复习", "自习", "上课", "考试", "打印", "提交",
            "提醒", "办", "见", "拿", "取", "交", "买", "接", "送", "考", "还", "吃", "喝", "写", "做"
        ].sorted { $0.count > $1.count }

        for marker in markers {
            guard let markerRange = text.range(of: marker) else { continue }
            let start = markerRange.upperBound
            let rawTail = text[start...].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTail.isEmpty else { continue }

            var location = rawTail
            for stopWord in stopWords {
                if let stopRange = location.range(of: stopWord), stopRange.lowerBound > location.startIndex {
                    location = String(location[..<stopRange.lowerBound])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    break
                }
            }

            if !location.isEmpty {
                if let locationRange = rawTail.range(of: location),
                   let upper = samePosition(locationRange.upperBound, in: rawTail, relativeTo: text[start...]) {
                    return (location, markerRange.lowerBound..<upper)
                }

                let end = text.index(start, offsetBy: location.count, limitedBy: text.endIndex) ?? text.endIndex
                return (location, markerRange.lowerBound..<end)
            }
        }

        if let leadingLocation = extractLeadingLocation(from: text) {
            return leadingLocation
        }

        return (nil, nil)
    }

    private static func extractLeadingLocation(from text: String) -> (location: String?, range: Range<String.Index>?)? {
        let patterns = [
            #"^([^，,。！？\s]{2,30}(大学|学院|学校|校区|中学|小学|医院|图书馆|体育馆|机场|火车站|高铁站|车站|酒店|宾馆|商场|公园|中心|大厦|广场))(?=考试|考|开会|上课|复习|自习|见|拿|取|交|买|接|送|还|吃|喝|写|做|打印|提交)"#,
            #"^([A-Za-zＡ-Ｚａ-ｚ]\s*[0-9]{1,4})"#,
            #"^([A-Za-zＡ-Ｚａ-ｚ]\s*[0-9零一二两三四五六七八九十]*\s*楼)"#,
            #"^([0-9零一二两三四五六七八九十]+\s*(号楼|楼|教室|会议室|实验室|考场))"#,
            #"^([^，,。！？\s]{1,8}(教学楼|教室|会议室|实验室|考场|宿舍|食堂))"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            guard let match = regex.firstMatch(in: text, range: range),
                  let matchRange = Range(match.range(at: 1), in: text) else {
                continue
            }

            let location = text[matchRange]
                .replacingOccurrences(of: " ", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !location.isEmpty {
                return (location, matchRange)
            }
        }

        return nil
    }

    private static func samePosition(
        _ index: String.Index,
        in substring: String,
        relativeTo original: Substring
    ) -> String.Index? {
        let offset = substring.distance(from: substring.startIndex, to: index)
        return original.index(original.startIndex, offsetBy: offset, limitedBy: original.endIndex)
    }

    private static func cleanedTitle(from text: String, locationRange: Range<String.Index>?) -> String {
        var title = text
        if let locationRange {
            title.removeSubrange(locationRange)
        }
        ["非常紧急", "紧急", "重要", "不急", "低优先级", "明天", "后天"].forEach {
            title = title.replacingOccurrences(of: $0, with: "")
        }
        [
            "今天", "上午", "中午", "下午", "晚上", "傍晚", "凌晨",
            "下周", "周一", "周二", "周三", "周四", "周五", "周六", "周日", "周天",
            "星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日", "星期天",
            "礼拜一", "礼拜二", "礼拜三", "礼拜四", "礼拜五", "礼拜六", "礼拜日", "礼拜天"
        ].forEach {
            title = title.replacingOccurrences(of: $0, with: "")
        }
        title = title.replacingOccurrences(
            of: #"[0-9零一二两三四五六七八九十]{1,3}\s*[:：]\s*[0-9零一二两三四五六七八九十]{1,3}|[0-9零一二两三四五六七八九十]{1,3}\s*点\s*(半|[0-9零一二两三四五六七八九十]{1,3}\s*分?)?"#,
            with: "",
            options: .regularExpression
        )
        title = title.replacingOccurrences(of: #"\s*(到|至|-|—|~|～)\s*"#, with: " ", options: .regularExpression)
        title = title.replacingOccurrences(
            of: #"[0-9零一二两三四五六七八九十]{1,3}\s*月\s*[0-9零一二两三四五六七八九十]{1,3}\s*(日|号)?\s*(到|至|-|—|~|～)\s*([0-9零一二两三四五六七八九十]{1,3}\s*月\s*)?[0-9零一二两三四五六七八九十]{1,3}\s*(日|号)?"#,
            with: "",
            options: .regularExpression
        )
        title = title.replacingOccurrences(
            of: #"[0-9零一二两三四五六七八九十]{1,3}\s*月\s*[0-9零一二两三四五六七八九十]{1,3}\s*(日|号)?"#,
            with: "",
            options: .regularExpression
        )
        return title
            .replacingOccurrences(of: "提醒我", with: "")
            .replacingOccurrences(of: "添加", with: "")
            .replacingOccurrences(of: "安排", with: "")
            .replacingOccurrences(of: "帮我", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeSpokenText(_ text: String) -> String {
        var normalized = text
            .replacingOccurrences(of: "六级", with: "__CET6__")
            .replacingOccurrences(of: "四级", with: "__CET4__")
        let pattern = #"([A-Za-zＡ-Ｚａ-ｚ])\s*([零一二两三四五六七八九十0-9]{1,6})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return normalized }

        let matches = regex.matches(in: normalized, range: NSRange(normalized.startIndex..<normalized.endIndex, in: normalized))
        for match in matches.reversed() {
            guard let fullRange = Range(match.range(at: 0), in: normalized),
                  let letterRange = Range(match.range(at: 1), in: normalized),
                  let numberRange = Range(match.range(at: 2), in: normalized) else {
                continue
            }

            let letter = String(normalized[letterRange]).uppercased()
            let rawNumber = String(normalized[numberRange])
            if let digits = parseDigitSequence(rawNumber) {
                normalized.replaceSubrange(fullRange, with: letter + digits)
            }
        }
        return normalized
            .replacingOccurrences(of: "__CET6__", with: "六级")
            .replacingOccurrences(of: "__CET4__", with: "四级")
    }

    private static func parseDigitSequence(_ text: String) -> String? {
        if text.allSatisfy({ $0.isASCII && $0.isNumber }) {
            return text
        }

        let digits: [Character: String] = [
            "零": "0", "一": "1", "二": "2", "两": "2", "三": "3", "四": "4",
            "五": "5", "六": "6", "七": "7", "八": "8", "九": "9"
        ]

        var output = ""
        for char in text {
            if char.isASCII && char.isNumber {
                output.append(char)
            } else if let digit = digits[char] {
                output += digit
            } else if char == "十", output.isEmpty {
                output += "10"
            } else {
                return nil
            }
        }
        return output.isEmpty ? nil : output
    }
}
