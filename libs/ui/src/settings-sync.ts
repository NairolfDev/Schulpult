import { InjectionToken } from "@angular/core";
import { SettingsSyncClient } from "./settings-sync-client";
import publicFirebaseConfig from "./firebase-public.json";

export type { StartTab, SyncSettings } from "./settings-sync-client";
export {
  ABSENCE_THRESHOLD,
  EXCUSE_DEADLINE,
  clampSetting,
  HOME_CARDS,
  START_TABS,
  homeCardOrder,
  homeHiddenCards,
} from "./settings-sync-client";

export const SETTINGS_SYNC = new InjectionToken<SettingsSyncClient>(
  "Schulpult device settings sync",
  {
    providedIn: "root",
    factory: () => {
      let storage: Storage | undefined;
      try {
        storage = globalThis.localStorage;
      } catch {
        /* Some contexts disable local storage. */
      }
      return new SettingsSyncClient(
        publicFirebaseConfig,
        undefined,
        undefined,
        storage,
      );
    },
  },
);
