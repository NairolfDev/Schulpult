import { bootstrapApplication } from "@angular/platform-browser";
import { SCHOOL_GATEWAY, SchoolShell } from "@schulpult/ui";
import { BrowserSchoolGateway } from "./school-gateway";

bootstrapApplication(SchoolShell, {
  providers: [
    { provide: SCHOOL_GATEWAY, useFactory: () => new BrowserSchoolGateway() },
  ],
}).catch(() => {
  document
    .querySelector("school-shell")
    ?.replaceChildren("Schulpult konnte nicht gestartet werden.");
});
