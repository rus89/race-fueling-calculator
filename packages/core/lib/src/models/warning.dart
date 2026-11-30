// ABOUTME: Defines stable codes, severity levels, and display text for plan warnings.
// ABOUTME: Carries the facts behind a check for any plan consumer.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'warning.g.dart';

enum Severity {
  @JsonValue('critical')
  critical,
  @JsonValue('advisory')
  advisory,
}

enum WarningCode {
  gutToleranceExceeded,
  singleSourceOverload,
  caffeineCeiling,
  fuelingGap,
  lowGlucoseFructoseRatio,
  highGlucoseFructoseRatio,
  carbDrop,
  aidStationUndefined,
  aidStationTimeOutOfRange,
  aidStationDistanceOutOfRange,
  aidStationRaceDistanceMissing,
  aidStationsMerged,
  intervalCarbsOverTarget,
  productNotFound,
  productDepleted,
  customCurveIncomplete,
  altitudeTargetUnderdelivered,
  unspecified,
}

@JsonSerializable()
class Warning extends Equatable {
  final Severity severity;
  final WarningCode code;
  final String title;
  final String detail;

  /// Optional JSON-safe values used to explain the check.
  @JsonKey(includeIfNull: false)
  final Map<String, Object?>? context;

  Warning({
    required this.severity,
    required this.code,
    required this.title,
    required this.detail,
    Map<String, Object?>? context,
  }) : context = context == null ? null : Map.unmodifiable(context);

  factory Warning.fromJson(Map<String, dynamic> json) {
    // Previously serialized warnings carried a message and sometimes a slot.
    if (json['message'] case final String message
        when !json.containsKey('code')) {
      return _$WarningFromJson({
        'severity': json['severity'],
        'code': WarningCode.unspecified.name,
        'title': 'Plan warning',
        'detail': message,
        if (json['entryIndex'] case final num index)
          'context': <String, Object?>{'entryIndex': index.toInt()},
      });
    }
    return _$WarningFromJson(json);
  }

  Map<String, dynamic> toJson() => _$WarningToJson(this);

  @override
  List<Object?> get props => [severity, code, title, detail, context];
}
