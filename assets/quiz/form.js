// Liest und füllt die Antwortfelder einer von Moodle gerenderten Quizseite. Wird von Android und iOS in die
// Web-Ansicht geladen und von Web und Desktop auf das Dokument eines script-losen iframes angewendet.
(function (scope) {
  const SKIP = new Set(["submit", "button", "image", "reset", "file"]);
  const usable = (el) => el.name && !el.disabled && !SKIP.has(el.type) && !/:flagged$/.test(el.name);
  const fields = (root) => Array.from(root.querySelectorAll("input, select, textarea")).filter(usable);

  // [{name, value}] wie ein Formular: Bei gleichem Namen gewinnt das letzte Feld (Moodle stellt Kästchen eine versteckte 0 voran).
  function collect(root) {
    const out = new Map();
    for (const el of fields(root)) {
      if ((el.type === "radio" || el.type === "checkbox") && !el.checked) continue;
      out.delete(el.name);
      out.set(el.name, el.value);
    }
    return Array.from(out, ([name, value]) => ({ name, value }));
  }

  // Setzt einen lokalen Entwurf ein. Versteckte Felder (sequencecheck) kommen immer frisch vom Server.
  function restore(root, saved) {
    const values = new Map(saved.map((f) => [f.name, f.value]));
    for (const el of fields(root)) {
      if (el.type === "hidden" || !values.has(el.name)) continue;
      const value = values.get(el.name);
      if (el.type === "radio" || el.type === "checkbox") el.checked = el.value === value;
      else el.value = value;
    }
  }

  // Anhänge und Fragen mit eigener Oberfläche gehen nur im Browser.
  const needsBrowser = (root) => !!root.querySelector(".filemanager, .filepicker, .fp-content, .draghome, .dropzones, .ddarea, canvas");

  function watch(root, changed) {
    root.addEventListener("submit", (e) => e.preventDefault(), true);
    root.addEventListener("click", (e) => { if (e.target.closest && e.target.closest("a, button, input[type=submit]")) e.preventDefault(); }, true);
    for (const type of ["input", "change"]) root.addEventListener(type, () => changed(collect(root)));
  }

  scope.SchulpultQuiz = { collect, restore, watch, needsBrowser };
})(globalThis);
