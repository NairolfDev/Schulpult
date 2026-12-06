# units_watch_payload

The data the Schulpult phone app sends to the watch: today and the next school days, the absence total and the next exam.
The format is plain JSON and **is the contract between three apps**:

| Side | Code |
|---|---|
| Phone (Android, iOS) | `lib/core/services/watch_sync_service.dart` builds it |
| Wear OS | `apps/wear` reads it with this package |
| watchOS | `ios/UnitsWatch/WatchPayload.swift` decodes the same JSON |

## Transport

The phone calls `watch_connectivity`'s `updateApplicationContext({'units': <json string>, 'v': 1})`:
- Android: a Wearable `DataItem` at `/watch_connectivity`. The phone and watch app must have the same application ID (`dev.nairolf.schulpult`) **and the same signing key**.
- iOS: `WCSession.updateApplicationContext`; the watch reads `receivedApplicationContext["units"]`.

The phone resends it after every sync; the watch keeps the last copy and works offline.

## Format (v1)

Times are local wall-clock times without a zone: `yyyy-MM-ddTHH:mm`.
Field names are short to keep the payload small (DataItems are limited to 100 KB; a week is about 4 KB).

```json
{
  "v": 1,
  "at": "2026-12-07T07:42",
  "lang": "de",
  "profile": "HTL Grieskirchen · 4AHIT",
  "days": [
    {
      "date": "2026-12-07",
      "lessons": [
        {"s": "2026-12-07T08:00", "e": "2026-12-07T09:40", "sub": "AM", "name": "Angewandte Mathematik",
         "room": "E12", "teacher": "MAI", "st": "normal", "c": 4284955319, "note": ""}
      ]
    }
  ],
  "abs": {"h": 21, "max": 32},
  "exam": {"date": "2026-12-10", "sub": "NVS", "title": "Test Netzwerke"}
}
```

`st` is one of `normal`, `cancelled`, `changed` (substitution or room change), `exam`, `extra` (additional or special lesson).
`c` is the subject color as ARGB integer (matches the phone's timetable).
Unknown fields must be ignored; a newer major format bumps `v`.
