import Foundation

/// A one-hour window for the day's first completed focus session, in local clock time.
/// Only the aggregate survives the analysis. No dates, session IDs or individual starts are retained.
public struct FirstFocusPattern: Equatable, Sendable {
    public let windowStartMinute: Int
    public let matchedDays: Int
    public let sampleDays: Int
    public let durationMinutes: Int

    private struct Sample {
        let start: Date
        let minute: Int
        let seconds: Int
    }

    static func infer(from recent: [EventEnvelope], calendar: Calendar) -> FirstFocusPattern? {
        let days = firstSessions(in: recent, calendar: calendar).sorted { $0.minute < $1.minute }
        guard days.count >= 3 else { return nil }

        // Every largest set of starts fitting in one hour can be found by anchoring
        // at its earliest minute. Do not wrap the end of the day through midnight.
        let groups = days.indices.map { index in
            days[index...].prefix { $0.minute < days[index].minute + 60 }
        }
        guard let count = groups.map(\.count).max(), count >= 3 else { return nil }
        let winners = groups.filter { $0.count == count }
        // Two separate, equally common routines have no clear winner. Among overlapping
        // alternatives, prefer the tightest group, then the earlier one.
        guard let earliest = winners.first, let latest = winners.last,
              earliest.endIndex > latest.startIndex,
              let match = winners.min(by: { span($0) < span($1) }),
              let first = match.first, let last = match.last else { return nil }

        let durations = match.map(\.seconds).sorted()
        let middleSum = durations[(count - 1) / 2] + durations[count / 2]
        return FirstFocusPattern(
            windowStartMinute: windowStart(first: first.minute, last: last.minute),
            matchedDays: count, sampleDays: days.count,
            durationMinutes: Int((Double(middleSum) / 120).rounded())
        )
    }

    private static func firstSessions(in events: [EventEnvelope], calendar: Calendar) -> [Sample] {
        var sessions: [UUID: [EventEnvelope]] = [:]
        for event in events {
            switch event.kind {
            case .pomodoroStarted(let focus), .pomodoroFocusCompleted(let focus), .pomodoroFocusSkipped(let focus):
                sessions[focus.sessionID, default: []].append(event)
            default: continue
            }
        }

        var days: [Date: [Sample]] = [:]
        for records in sessions.values where records.count == 2 {
            // Require exactly one start and one completion. A skip or duplicate invalidates
            // the pair. Pauses may extend elapsed time but cannot shorten the planned focus.
            let pair = records.sorted { $0.occurredAt < $1.occurredAt }
            let start = pair[0].occurredAt
            let end = pair[1].occurredAt
            guard pair[0].id != pair[1].id,
                  case .pomodoroStarted(let planned) = pair[0].kind,
                  case .pomodoroFocusCompleted(let completed) = pair[1].kind,
                  planned.durationSeconds == completed.durationSeconds,
                  completed.durationSeconds >= AppState.focusMinuteRange.lowerBound * 60,
                  completed.durationSeconds <= AppState.focusMinuteRange.upperBound * 60,
                  end.timeIntervalSince(start) >= Double(completed.durationSeconds),
                  calendar.isDate(start, inSameDayAs: end) else { continue }

            let day = calendar.startOfDay(for: start)
            let minute = calendar.component(.hour, from: start) * 60 + calendar.component(.minute, from: start)
            days[day, default: []].append(Sample(start: start, minute: minute, seconds: completed.durationSeconds))
        }
        return days.values.compactMap { sessions in
            // A simultaneous start under two IDs cannot identify a unique first round.
            guard let first = sessions.min(by: { $0.start < $1.start }),
                  sessions.filter({ $0.start == first.start }).count == 1 else { return nil }
            return first
        }
    }

    private static func span(_ group: ArraySlice<Sample>) -> Int {
        group[group.endIndex - 1].minute - group[group.startIndex].minute
    }

    private static func windowStart(first: Int, last: Int) -> Int {
        // Keep every matched start in [start, start + 60) when rounding to a quarter hour.
        let allowed = max(0, last - 59)...min(first, 23 * 60)
        let centered = (first + last) / 2 - 30
        return allowed.filter { $0.isMultiple(of: 15) }
            .min { abs($0 - centered) < abs($1 - centered) }
            ?? min(max(centered, allowed.lowerBound), allowed.upperBound)
    }
}
