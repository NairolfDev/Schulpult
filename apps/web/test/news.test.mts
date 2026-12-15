import assert from "node:assert/strict";
import { test } from "node:test";
import { newsItems } from "../src/school-gateway.ts";

test("news keeps subject and text and drops empty entries", () => {
  const items = newsItems({
    data: { messagesOfDay: [
      { subject: "Ausflug", text: "<p>Morgen</p>" },
      { subject: " ", text: "" },
      { text: "Nur Text" },
    ] },
  });
  assert.deepEqual(items, [
    { id: 0, title: "Ausflug", description: "<p>Morgen</p>" },
    { id: 2, title: "", description: "Nur Text" },
  ]);
  assert.deepEqual(newsItems(null), []);
  assert.deepEqual(newsItems([{ subject: "A", text: "" }]), [{ id: 0, title: "A", description: "" }]);
});
