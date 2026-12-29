import '../control.dart';
import 'agent.dart';
import 'alert.dart';
import 'checklist.dart';
import 'dial.dart';
import 'input.dart';
import 'launch.dart';
import 'loading.dart';
import 'lock.dart';
import 'mode.dart';
import 'stepper.dart';
import 'tabs.dart';

final cockpitControls = <Control>[
  cockpitLaunch,
  cockpitDial,
  cockpitChecklist,
  cockpitLock,
  cockpitMode,
  cockpitAlert,
  cockpitTabs,
  cockpitAgent,
  cockpitLoading,
  cockpitStepper,
  cockpitInput,
];
