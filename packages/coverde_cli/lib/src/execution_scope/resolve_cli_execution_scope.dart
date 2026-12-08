import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';

/// The execution scope of [snapshot].
///
/// Every process is unknown until a later change recognizes one layout.
CliExecutionScope resolveCliExecutionScope(PlatformSnapshot snapshot) {
  return const UnknownCliExecutionScope();
}
