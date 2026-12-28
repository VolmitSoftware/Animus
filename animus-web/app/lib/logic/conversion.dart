/// Conversions that run in slices, so that the page can draw and stop them.
library;

/// How far a conversion is. The last step has the [result].
final class ConversionStep<T extends Object> {
  const ConversionStep(this.done, this.total, [this.result]);

  final int done, total;
  final T? result;
}

/// Runs a conversion to its end in one go.
T runConversion<T extends Object>(Iterable<ConversionStep<T>> steps) => steps.last.result!;
