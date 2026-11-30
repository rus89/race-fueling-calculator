// ABOUTME: JSON converters for Duration stored as an integer number of minutes.
// ABOUTME: Shared by race inputs and timed fuel output JSON annotations.

Duration durationFromJson(int minutes) => Duration(minutes: minutes);
int durationToJson(Duration duration) => duration.inMinutes;
