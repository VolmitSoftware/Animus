/// The converters for files of other plugins. The page loads this part of the
/// program when somebody converts something.
library;

import 'dart:typed_data';

import 'citizens/citizens_converter.dart';
import 'conversion.dart';
import 'denizen/denizen_converter.dart';
import 'shopkeepers/shopkeepers_converter.dart';

Iterable<ConversionStep<CitizensPreview>> citizens(Uint8List save, Map<String, String> worlds) => citizensSteps(decodeSaves(save), worlds);

/// [citizens] is the save that the links of the shops are checked against.
Iterable<ConversionStep<ShopkeepersPreview>> shopkeepers(Uint8List save, {Uint8List? config, Uint8List? citizens}) => shopkeepersSteps(
  decodeShopkeepersSource(save, 'save.yml'),
  config: config == null ? null : decodeShopkeepersSource(config, 'config.yml'),
  citizens: citizens == null ? null : decodeShopkeepersSource(citizens, 'saves.yml'),
);

/// [citizens] is the save that the assignments of the scripts belong to.
Iterable<ConversionStep<DenizenPreview>> denizen(DenizenInput input, {Uint8List? citizens}) => denizenSteps(
  DenizenInput(
    scripts: input.scripts,
    citizens: citizens == null ? null : decodeSaves(citizens),
    serverFlags: input.serverFlags,
    playerFlags: input.playerFlags,
  ),
);
