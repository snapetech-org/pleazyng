import 'dart:ffi';
import 'dart:io';

int get sourceProcessId => pid;

/// A zero-signal POSIX probe / zero-time Windows process wait. No signal is
/// delivered, no shell is launched, and unknown/denied access fails closed.
bool sourceProcessMayBeAlive(int process) {
  if (process <= 0 || process > 0x7fffffff || process == pid) return true;
  try {
    if (Platform.isWindows) {
      final library = DynamicLibrary.open('kernel32.dll');
      final open = library
          .lookupFunction<Pointer<Void> Function(Uint32, Int32, Uint32), Pointer<Void> Function(int, int, int)>(
            'OpenProcess',
            isLeaf: true,
          );
      final error = library.lookupFunction<Uint32 Function(), int Function()>('GetLastError', isLeaf: true);
      final wait = library.lookupFunction<Uint32 Function(Pointer<Void>, Uint32), int Function(Pointer<Void>, int)>(
        'WaitForSingleObject',
        isLeaf: true,
      );
      final close = library.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
        'CloseHandle',
        isLeaf: true,
      );
      final handle = open(0x00100000, 0, process); // SYNCHRONIZE only.
      if (handle == nullptr) return error() != 87; // ERROR_INVALID_PARAMETER: no such PID.
      try {
        return wait(handle, 0) != 0; // Only WAIT_OBJECT_0 confirms termination.
      } finally {
        close(handle);
      }
    }
    final library = DynamicLibrary.process();
    final probe = library.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('kill', isLeaf: true);
    final errnoName = Platform.isAndroid
        ? '__errno'
        : (Platform.isIOS || Platform.isMacOS ? '__error' : '__errno_location');
    final errno = library.lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(errnoName, isLeaf: true);
    return probe(process, 0) == 0 || errno().value != 3; // ESRCH alone proves it is gone.
  } on Object {
    return true;
  }
}
