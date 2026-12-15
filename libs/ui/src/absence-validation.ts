import type { AbsenceReport } from "./gateway";

export function validAbsenceReport(r: AbsenceReport): boolean {
  const validDate = (n: number) => {
    if (!Number.isInteger(n) || n < 10000101 || n > 99991231) return false;
    const y = Math.floor(n / 10000),
      m = Math.floor(n / 100) % 100,
      d = n % 100;
    const date = new Date(0);
    date.setUTCFullYear(y, m - 1, d);
    return (
      date.getUTCFullYear() === y &&
      date.getUTCMonth() === m - 1 &&
      date.getUTCDate() === d
    );
  };
  const validTime = (n: number) =>
    Number.isInteger(n) && n >= 0 && n <= 2359 && n % 100 < 60;
  return (
    validDate(r.startDate) &&
    validDate(r.endDate) &&
    validTime(r.startTime) &&
    validTime(r.endTime) &&
    (r.startDate < r.endDate ||
      (r.startDate === r.endDate && r.startTime < r.endTime)) &&
    ["Krankheit", "Arzttermin", "Privater Grund"].includes(r.reason) &&
    typeof r.note === "string" &&
    r.note.length <= 1000
  );
}
