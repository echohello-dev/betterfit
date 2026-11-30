import Foundation

import BetterFit

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// MARK: - health-summary

/// Prints a weekly training report for a parsed Apple Health export.
@main
struct HealthSummaryCommand {

    static func main() {
        exit(run(arguments: Array(CommandLine.arguments.dropFirst())))
    }

    // MARK: - Arguments

    private enum Format: String {
        case text
        case csv
        case json
    }

    private struct Options {
        var path: String?
        var weeks = 8
        var format = Format.text
    }

    private enum Parsed {
        case help
        case options(Options)
        case failure(String)
    }

    private static let usage = """
        usage: health-summary <export.xml> [--weeks <n>] [--format text|csv|json]

        Parses an Apple Health export file and reports weekly training totals.

          --weeks <n>     number of most recent weeks to report, default 8
          --format <fmt>  text, csv or json, default text
          --help          show this message
        """

    private static func run(arguments: [String]) -> Int32 {
        switch parse(arguments) {
        case .help:
            print(usage)
            return 0
        case .failure(let message):
            return failure(message)
        case .options(let options):
            guard let path = options.path else {
                print(usage)
                return 2
            }
            return report(at: path, weeks: options.weeks, format: options.format)
        }
    }

    private static func parse(_ arguments: [String]) -> Parsed {
        var options = Options()
        var remaining = arguments
        while let argument = remaining.first {
            remaining.removeFirst()
            if let result = parseOption(argument, &options, &remaining) {
                return result
            }
        }
        return .options(options)
    }

    /// Apply one option. Returns a result when the option ends the parse.
    private static func parseOption(
        _ argument: String,
        _ options: inout Options,
        _ remaining: inout [String]
    ) -> Parsed? {
        switch argument {
        case "--help", "-h":
            return .help
        case "--weeks":
            guard let value = takeValue(&remaining) else { return .failure("--weeks needs a number") }
            guard let weeks = Int(value), weeks > 0 else {
                return .failure("--weeks needs a positive number, got \(value)")
            }
            options.weeks = weeks
        case "--format":
            guard let value = takeValue(&remaining) else { return .failure("--format needs a value") }
            guard let format = Format(rawValue: value) else {
                return .failure("--format needs text, csv or json, got \(value)")
            }
            options.format = format
        default:
            guard options.path == nil else { return .failure("unexpected argument \(argument)") }
            options.path = argument
        }
        return nil
    }

    private static func takeValue(_ remaining: inout [String]) -> String? {
        guard let value = remaining.first else { return nil }
        remaining.removeFirst()
        return value
    }

    // MARK: - Report

    private static func report(at path: String, weeks: Int, format: Format) -> Int32 {
        let url = URL(fileURLWithPath: path)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return failure("cannot read \(path): \(error.localizedDescription)")
        }

        let export: HealthExport
        do {
            export = try HealthExportParser.parseExport(data: data)
        } catch {
            return failure("cannot parse \(path): \(error)")
        }

        let report = export.trainingReport(weeks: weeks)
        switch format {
        case .text:
            print(report.text)
        case .csv:
            guard let text = try? report.weeks.csvString() else {
                return failure("cannot encode the weekly summaries as CSV")
            }
            print(text, terminator: "")
        case .json:
            guard let json = try? report.weeks.jsonData() else {
                return failure("cannot encode the weekly summaries as JSON")
            }
            FileHandle.standardOutput.write(json)
            print()
        }
        return 0
    }

    // MARK: - Failure

    private static func failure(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data("health-summary: \(message)\n".utf8))
        return 1
    }
}
