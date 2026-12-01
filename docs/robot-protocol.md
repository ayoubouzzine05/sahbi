# MIMO body protocol (v1 + body extensions)

This file is the short, current view. The full wire spec (BLE GATT UUIDs, framing, handshake, error codes, security) is in [`ROBOT_PROTOCOL.md`](ROBOT_PROTOCOL.md). The source of truth is the code in `lib/features/robot_link/protocol.dart`.

**Status: NOT VERIFIED on hardware.** No MIMO robot exists yet. Everything below runs against `SimulatedRobotTransport`, which sends real BLE frames at MTU 23, and is covered by unit tests.

## 1. Where the protocol sits

```
brain (behaviour, initiative, personality, memory, perception)
        │  talks only to RobotBody (lib/core/robot_body.dart)
        ▼
     BodyHub ── fans every actuator call out, merges every sense, logs, guards motion
      ├── PhoneBody      screen face, phone speaker, camera, accelerometer, battery, haptics
      ├── SimulatedBody  tests (records calls, emits fake senses)
      └── LinkBody       a robot over BLE or Wi-Fi → this protocol
```

Capabilities degrade gracefully. If the robot has no `head`, then `headTo(pan, tilt)` turns the face's gaze instead. If no body has `motors`, `move()` returns false and nothing else happens.

## 2. Frame

Every message is one UTF-8 JSON object:

```json
{"v":1, "seq":42, "type":"head.move", "payload":{"pan":0.3,"tilt":-0.1}, "ack":true}
```

| Field | Meaning |
|---|---|
| `v` | protocol version. Any other version gets error 1 |
| `seq` | id, 0–65535, increments per sender. Acks echo it as `payload.ref` |
| `type` | command or event name (below) |
| `payload` | object |

Over BLE, each message gets a **CRC-16/CCITT-FALSE checksum** appended and is cut into fragments with a 6-byte header: version, flags, seq, index, count. A bad checksum gets error 3. Over Wi-Fi (WebSocket), each text frame carries one message and TCP handles integrity.

## 3. Commands (app → robot)

| Type | Payload | Validation in `RobotCodec` | Body call |
|---|---|---|---|
| `face.set_emotion` | `{emotion, intensity}` | intensity 0..1 | `showFace` |
| `face.look` | `{x, y}` | −1..1 | `look` |
| `face.act` *(new)* | `{act}` | string (eat, drink, love, scared…) | `playAct` |
| `face.text` *(new)* | `{text}` | ≤ 64 chars (longer is cut) | `faceText` |
| `behavior.state` *(new)* | `{state, blink_min_s, blink_max_s, lid, widen}` | state string | `setMood` |
| `head.move` *(new)* | `{pan, tilt}` | each −1..1 | `headTo` |
| `led.set` *(new)* | `{rgb}` | int 0..0xFFFFFF | `setLed` |
| `audio.sound` *(new)* | `{id}` | string (built-in earcon) | `playSound` |
| `motor.move` | `{left, right, duration_ms}` | \|speed\| ≤ 0.5, 1–2000 ms | `move` |
| `motor.stop` | – | – | `stopMotion` |
| `system.ping` | – | – | heartbeat |

## 4. Telemetry and events (robot → app)

| Type | Payload | Sense |
|---|---|---|
| `system.pong` | `{ref}` | link alive |
| `sensor.battery` | `{level 0..1, charging?}` | `BatterySense` |
| `sensor.distance` *(new)* | `{m}` | `DistanceSense` |
| `sensor.bump` *(new)* | `{side}` | `BumpSense` |
| `sensor.cliff` *(new)* | `{side?}` | `CliffSense` |
| `sensor.imu` | `{ax, ay, az, gx?, gy?, gz?}` | `ImuSample` (used for shake → dizzy) |
| `sensor.touch` | `{zone, kind}` | `TouchSense` |
| `sensor.presence` | `{present, distance_m?}` | `PresenceSense` |

`system.hello_ack.capabilities` lists what the robot has: `face audio touch presence imu battery motor head led distance bump cliff`. The app maps `audio` to `speaker` and `motor` to `motors`.

## 5. Safety (firmware must enforce it; the app enforces it too)

1. **Heartbeat watchdog, 500 ms.** Motors stop unless a new `motor.move` arrives within 500 ms. If no traffic arrives for 6 s, the link is lost and everything stops.
2. **Speed limits.** \|left\|, \|right\| ≤ 0.5, and each move lasts at most 2 s. The app clamps before encoding, and the codec rejects anything over the limit with error 5. The firmware clamps again.
3. **Reflexes run on the robot, not the phone.** On `cliff` or `bump`, the robot stops its motors first, then reports the event. It never waits for the app.
4. **The app drives only when both are true:**
   - the link is confirmed (hello_ack received, heartbeat alive);
   - the owner has turned on Settings → Robot → **Robot motion** (off by default) and **Calm mode** is off.

   Otherwise `BodyHub.move()` refuses and logs `move refused` in the Debug screen. Turning motion off (or Calm mode on) sends `motor.stop` at once.
5. Low battery may refuse movement (error 7).

## 6. Testing

- `test/unit/protocol_body_test.dart`: validation of the new types.
- `test/unit/link_body_test.dart`: LinkBody over SimulatedRobotTransport (face, head, LED, motion clamp and guard, senses).
- `test/unit/body_hub_test.dart`: fan-out, motion guard, merged senses.
- Debug screen → Bodies shows which bodies are attached and their capabilities.
