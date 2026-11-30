// ABOUTME: Barrel export for the race_fueling_core package.
// ABOUTME: Re-exports all public models, engine functions, and storage interfaces.
library;

export 'src/models/warning.dart';
export 'src/models/product.dart';
export 'src/models/athlete_profile.dart';
export 'src/models/race_config.dart';
export 'src/models/fueling_plan.dart';
export 'src/models/fuel_event.dart';
export 'src/models/drink_plan.dart';
export 'src/models/carb_sample.dart';
export 'src/models/duration_converter.dart';

export 'src/engine/plan_engine.dart';
export 'src/engine/aid_station_projection.dart'
    show projectAidStationMin, projectAidStops;
export 'src/engine/timeline_builder.dart' show TimeSlot;
export 'src/engine/environmental.dart' show EnvironmentalAdjustments;
export 'src/formatting/fueling_readout.dart';

export 'src/storage/storage_adapter.dart';
export 'src/storage/product_library.dart';
export 'src/storage/schema_migration.dart';
export 'src/data/built_in_products.dart';
