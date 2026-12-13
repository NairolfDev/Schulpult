import { InjectionToken } from "@angular/core";
import { SettingsSyncClient } from "./settings-sync-client";
import publicFirebaseConfig from "./firebase-public.json";

export type { SyncSettings } from "./settings-sync-client";

export const SETTINGS_SYNC = new InjectionToken<SettingsSyncClient>(
  "Schulpult device settings sync",
  {
    providedIn: "root",
    factory: () => new SettingsSyncClient(publicFirebaseConfig),
  },
);
