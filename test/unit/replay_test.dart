import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/core/robot_body.dart';

import '../support/replay.dart';

void main() {
  testWidgets('a short session drives the robot body like the phone face', (
    t,
  ) async {
    final r = await replay(t, '''
      0     behave wake        # "MIMO!"
      300   emotion happy      # the brain answered happily
      2000  behave listenEnd
      2100  behave conversationEnd
      4000  touch head         # a touch on the robot cheers it up
    ''');
    expect(r.moods.first, 'listening');
    expect(r.moods, contains('playful'));
    expect(r.calls, containsAllInOrder(['setMood', 'headTo', 'showFace']));
    expect(r.body.mood, 'playful');
    expect(r.log.items.any((e) => e.action == 'showFace'), isTrue);
  });

  testWidgets('a phone-sized body (no head) gets eye glances instead', (
    t,
  ) async {
    final r = await replay(t, '0 behave wake', capabilities: {Capability.face});
    expect(r.calls, contains('look'));
    expect(r.calls, isNot(contains('headTo')));
  });

  testWidgets('nothing in a session moves the motors while motion is off', (
    t,
  ) async {
    final r = await replay(t, '''
      0    behave wake
      100  presence on
      500  distance 0.2
      600  bump front
      700  cliff front
      900  touch back
    ''');
    expect(r.calls, isNot(contains('move')));
  });

  testWidgets('unknown events fail loudly (scripts stay honest)', (t) async {
    await expectLater(replay(t, '0 dance'), throwsArgumentError);
  });
}
