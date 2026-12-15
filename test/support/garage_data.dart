import 'dart:io';

import 'package:garagerunner_mobile/garage/data/garage_data.dart';

/// The dashboard sample data, read from the asset file (what `main` loads).
final sampleGarageData = GarageData.parse(
  File(GarageData.asset).readAsStringSync(),
);

final garageDataOverride = garageDataProvider.overrideWithValue(
  sampleGarageData,
);
