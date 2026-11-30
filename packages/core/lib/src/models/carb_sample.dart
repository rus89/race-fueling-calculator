// ABOUTME: Defines one point on a plan's rolling carb intake curve.
// ABOUTME: Identifies the earliest peak for consistent charts and warnings.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'carb_sample.g.dart';

@JsonSerializable()
class CarbSample extends Equatable {
  final Duration time;
  final double rollingGPerHr;

  CarbSample({required this.time, required double rollingGPerHr})
    : assert(rollingGPerHr.isFinite && rollingGPerHr >= 0),
      rollingGPerHr = rollingGPerHr.isFinite && rollingGPerHr >= 0
          ? rollingGPerHr
          : 0;

  factory CarbSample.fromJson(Map<String, dynamic> json) =>
      _$CarbSampleFromJson(json);

  Map<String, dynamic> toJson() => _$CarbSampleToJson(this);

  /// The highest rate in a time-ordered series, with ties kept at the first time.
  static CarbSample? peakOf(Iterable<CarbSample> samples) {
    CarbSample? peak;
    for (final sample in samples) {
      if (peak == null || sample.rollingGPerHr > peak.rollingGPerHr) {
        peak = sample;
      }
    }
    return peak;
  }

  @override
  List<Object?> get props => [time, rollingGPerHr];
}
