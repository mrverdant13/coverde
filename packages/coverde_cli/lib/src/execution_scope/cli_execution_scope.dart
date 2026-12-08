/// How this process was started.
sealed class CliExecutionScope {
  const CliExecutionScope();

  /// Verbose lines for this scope.
  List<String> get logLines;
}

/// A process whose start path is not one of the recognized layouts.
final class UnknownCliExecutionScope extends CliExecutionScope {
  /// Creates an unknown scope.
  const UnknownCliExecutionScope();

  @override
  List<String> get logLines => const ['executionScope: unknown'];
}
