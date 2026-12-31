//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(os)
    import os
#endif

/// A `Timber` instance may be bound to a ``Channel`` at init to persist
/// entries at or above `minimumPersistedLevel` to disk. Any number of
/// instances may share one channel.
///
/// The persisted `category` of each entry is **call-derived**: by default it
/// is the file the logging call site lives in (from `#fileID`), unless
/// overridden with an explicit `category:` on the logging call. The
/// `category:` given at init is a separate, coarser facet that only
/// labels the `os.Logger` `(subsystem, category)` pair and is never written
/// to the channel.

public struct Timber: Sendable {

    // MARK: - Formatting

    /// What each log line includes.
    public struct Formatting: OptionSet, Sendable {

        public let rawValue: Int

        /// Leaves out the file, function and line.
        public static let omitSourceLocation = Formatting(rawValue: 1 << 0)

        /// Adds a short source location before the message.
        public static let decorateSourceLocation = Formatting(rawValue: 1 << 1)

        /// Leaves out the function name.
        public static let omitFunction = Formatting(rawValue: 1 << 2)

        /// Leaves out the file name.
        public static let omitFile = Formatting(rawValue: 1 << 3)

        /// Leaves out parameter labels.
        public static let omitParameterLabels = Formatting(rawValue: 1 << 4)

        /// Leaves out the line number.
        public static let omitLine = Formatting(rawValue: 1 << 5)

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }
    }

    // MARK: - Properties

    let subsystem: String
    let formatting: Formatting?
    let channel: Channel?
    let minimumPersistedLevel: TimberLogLevel
    #if canImport(os)
        private let logger: os.Logger
    #endif

    // MARK: - Initializers

    /// Creates a logger scoped to the given subsystem and category.
    /// - Parameters:
    ///   - subsystem: Reverse-DNS bundle identifier for the subsystem
    ///     (e.g. `"com.example.MyApp"`). Defaults to `"consulting.wells.Motley"`.
    ///   - category: A coarse, static label for `os.Logger` grouping (e.g.
    ///     `"network"`, `"ui"`). Defaults to `#fileID`. Independent from the
    ///     per-entry, call-derived `category:` on each logging call.
    ///   - formatting: What each line includes. Defaults to `nil`, which uses
    ///     the source location and parameter labels.
    ///   - channel: A ``Channel`` to persist entries to. Defaults to `nil`
    ///     (no persistence — messages still reach `os.Logger`).
    ///   - minimumPersistedLevel: Only entries at or above this level are
    ///     persisted to `channel`. Defaults to `.error`.
    public init(
        subsystem: String = "consulting.wells.Motley",
        category: String = #fileID,
        formatting: Formatting? = nil,
        channel: Channel? = nil,
        minimumPersistedLevel: TimberLogLevel = .error
    ) {
        self.subsystem = subsystem
        self.formatting = formatting
        self.channel = channel
        self.minimumPersistedLevel = minimumPersistedLevel
        #if canImport(os)
            self.logger = os.Logger(subsystem: subsystem, category: category)
        #endif
    }

    // MARK: - Console

    private func emit(_ message: String, level: TimberLogLevel) {
        #if canImport(os)
            switch level {
            case .debug:
                logger.debug("\(message)")
            case .info:
                logger.info("\(message)")
            case .notice:
                logger.notice("\(message)")
            case .error:
                logger.error("\(message)")
            }
        #else
            print("[\(subsystem)] \(level.rawValue): \(message)")
        #endif
    }

    // MARK: - Persistence

    /// Persists `message` to `channel` if bound and `level` is at or above
    /// `minimumPersistedLevel`. Fires off the actual write asynchronously so
    /// logging calls remain synchronous.
    private func persist(
        level: TimberLogLevel,
        message: String,
        category: String?,
        file: String,
        function: String,
        line: UInt
    ) {
        guard let channel, level >= minimumPersistedLevel else { return }
        let entry = TimberLogEntry(
            id: UUID(),
            timestamp: Date(),
            level: level,
            subsystem: subsystem,
            category: category ?? Self.defaultCategory(from: file),
            message: message,
            file: file,
            function: function,
            line: line
        )
        let generation = channel.currentGeneration
        Task {
            await channel.append(entry, generation: generation)
        }
    }

    // MARK: - Logging

    /// Logs a message at the debug level.
    public func debug(
        _ message: String,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let formatted = formatMessage(
            message,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .debug)
        persist(
            level: .debug,
            message: message,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }

    /// Logs a message at the info level.
    public func info(
        _ message: String,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let formatted = formatMessage(
            message,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .info)
        persist(
            level: .info,
            message: message,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }

    /// Logs a message at the notice level.
    public func notice(
        _ message: String,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let formatted = formatMessage(
            message,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .notice)
        persist(
            level: .notice,
            message: message,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }

    /// Logs a message at the error level.
    public func error(
        _ message: String,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let formatted = formatMessage(
            message,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .error)
        persist(
            level: .error,
            message: message,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }

    // MARK: - Convenience

    /// Logs a task-failure message at the error level.
    ///
    /// When `task` is non-nil the message is formatted as
    /// `"\(task) failed with error: \(message)"`; otherwise `message` is
    /// passed through unchanged.
    public func error(
        _ message: String,
        while task: String?,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let taskMessage = task.map { "\($0) failed with error: \(message)" } ?? message
        let formatted = formatMessage(
            taskMessage,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .error)
        persist(
            level: .error,
            message: taskMessage,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }

    /// Logs an `Error` value at the error level, optionally prefixed with a task name.
    public func error(
        _ error: any Error,
        while task: String? = nil,
        formatting: Formatting? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line,
        category: String? = nil,
    ) {
        let errorMessage = task.map { "\($0) failed with error: \(error)" } ?? "\(error)"
        let formatted = formatMessage(
            errorMessage,
            formatting: formatting ?? self.formatting,
            file: file,
            function: function,
            line: line
        )
        emit(formatted, level: .error)
        persist(
            level: .error,
            message: errorMessage,
            category: category,
            file: file,
            function: function,
            line: line
        )
    }
}

// MARK: - Helpers

extension Timber {

    /// Reduces a `#fileID` string to the persisted `category` for entries
    /// logged without an explicit `category:`.
    ///
    /// Steps applied in order:
    /// 1. Strip the module prefix and slash
    ///    `"MyApp/Networking/APIClient.swift"` → `"Networking/APIClient.swift"`
    /// 2. Strip the file extension
    ///    `"Networking/APIClient.swift"` → `"Networking/APIClient"`
    public static func defaultCategory(from file: String) -> String {
        var name = file
        if let slash = name.firstIndex(of: "/") {
            name = String(name[name.index(after: slash)...])
        }
        if let dot = name.lastIndex(of: ".") {
            name = String(name[..<dot])
        }
        return name
    }

    /// Reduces a `#fileID` string to the shortest useful label for log output.
    ///
    /// Steps applied in order:
    /// 1. Strip the module prefix and slash
    ///     `"MyApp/Labrador.swift"` → `"Labrador.swift"`
    /// 2. Strip the file extension
    ///     `"Labrador.swift"` → `"Labrador"`
    /// 3. Strip everything up to and including the last `+`, if present
    ///    `"Some+Scene"` → `"Scene"`, `"SomeViewModel"` → `"SomeViewModel"`
    public static func shortFile(_ fileID: String) -> String {
        var name = fileID
        if let slash = name.lastIndex(of: "/") {
            name = String(name[name.index(after: slash)...])
        }
        if let dot = name.lastIndex(of: ".") {
            name = String(name[..<dot])
        }
        if let plus = name.lastIndex(of: "+") {
            name = String(name[name.index(after: plus)...])
        }
        return name
    }

    func formatMessage(
        _ message: String,
        formatting: Formatting?,
        file: String,
        function: String,
        line: UInt
    ) -> String {
        guard
            let effectiveFormatting = formatting ?? self.formatting,
            !effectiveFormatting.isEmpty,
            !effectiveFormatting.contains(.omitSourceLocation)
        else { return message }
        var location = String()
        location.reserveCapacity(64)
        if !effectiveFormatting.contains(.omitFile) {
            location.append(Self.shortFile(file))
        }
        if !effectiveFormatting.contains(.omitFunction), !function.isEmpty {
            if !location.isEmpty { location.append(":") }
            if effectiveFormatting.contains(.omitParameterLabels) {
                location.append(function.functionBaseName)
            } else {
                location.append(function)
            }
        }
        if !effectiveFormatting.contains(.omitLine) {
            if !location.isEmpty { location.append(":") }
            location.append("\(line)")
        }
        guard !location.isEmpty else { return message }
        if effectiveFormatting.contains(.decorateSourceLocation) {
            return "\(message) [\(location)]"
        }
        return "\(message) \(location)"
    }
}
