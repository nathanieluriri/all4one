import 'cartoon/cartoon.dart';
import 'cockpit/cockpit.dart';
import 'control.dart';
import 'manga/manga.dart';
import 'pixel/pixel.dart';
import 'soap/soap.dart';

/// Every control by its name, like manga.button. The family files list them all, built or not, so a new one only
/// touches its own file.
final controls = <String, Control>{
  for (final c in [...mangaControls, ...cartoonControls, ...pixelControls, ...cockpitControls, ...soapControls]) c.id: c,
};
