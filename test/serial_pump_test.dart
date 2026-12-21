import 'dart:async';

import 'package:cupcake/utils/serial_pump.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a request during a pass runs another pass afterwards', () async {
    final gate = Completer<void>();
    var passes = 0;
    final pump = SerialPump(() async {
      passes++;
      if (passes == 1) await gate.future;
      return false;
    });

    final first = pump.request();
    expect(pump.running, isTrue);
    // Two "ready" events while the first link is still open.
    await pump.request();
    await pump.request();
    expect(passes, 1);

    gate.complete();
    await first;
    expect(passes, 2); // Coalesced into one more pass, not dropped.
    expect(pump.running, isFalse);
  });

  test('a pass that consumed an item drains the queue in turn', () async {
    final queue = ['first', 'second', 'third'];
    final taken = <String>[];
    final pump = SerialPump(() async {
      if (queue.isEmpty) return false;
      taken.add(queue.removeAt(0));
      return true;
    });

    await pump.request();
    expect(taken, ['first', 'second', 'third']);
    expect(queue, isEmpty);
  });

  test('a source that never runs dry is bounded per request', () async {
    var passes = 0;
    final pump = SerialPump(
      () async {
        passes++;
        return true;
      },
      maxPasses: 5,
    );

    await pump.request();
    expect(passes, 5);
    await pump.request();
    expect(passes, 10);
  });

  test('a failing pass releases the pump for the next request', () async {
    var fail = true;
    var passes = 0;
    final pump = SerialPump(() async {
      passes++;
      if (fail) throw StateError('transient');
      return false;
    });

    await expectLater(pump.request(), throwsStateError);
    expect(pump.running, isFalse);
    fail = false;
    await pump.request();
    expect(passes, 2);
  });
}
