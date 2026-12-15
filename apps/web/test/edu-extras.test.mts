import assert from "node:assert/strict";
import { test } from "node:test";
import {
  calendarEvents, courseProgress, postAttachment, postFiles, quizAttempts, quizzes, stripPostUrls, submissionFeedback,
} from "../../../libs/ui/src/edu-extras.ts";
import fixture from "../../../spec/fixtures/eduvidual_extras.json" with { type: "json" };

test("calendar events are sorted and unusable ones dropped", () => {
  const events = calendarEvents(fixture.calendar.response);
  assert.deepEqual(events.map((e) => [e.id, e.title, e.module, e.course, e.at]), fixture.calendar.expected);
  assert.deepEqual(calendarEvents(null), []);
  assert.deepEqual(calendarEvents({ events: "x" }), []);
});

test("course progress is clamped and optional", () => {
  assert.equal(courseProgress(40.4), 40);
  assert.equal(courseProgress("75"), 75);
  assert.equal(courseProgress(140), 100);
  assert.equal(courseProgress(null), undefined);
  assert.equal(courseProgress(undefined), undefined);
  assert.equal(courseProgress("x"), undefined);
});

test("feedback keeps grade, every teacher comment and attempt", () => {
  assert.deepEqual(submissionFeedback(fixture.feedback.graded.response), fixture.feedback.graded.expected);
  assert.deepEqual(submissionFeedback(fixture.feedback.open.response), fixture.feedback.open.expected);
  assert.deepEqual(submissionFeedback(null), { state: "open", graded: false });
});

test("quiz details and attempts", () => {
  assert.deepEqual(quizzes(fixture.quiz.response), fixture.quiz.expected);
  assert.deepEqual(quizAttempts(fixture.attempts.response), fixture.attempts.expected);
  assert.deepEqual(quizzes({}), []);
  assert.deepEqual(quizAttempts("x"), []);
});

test("forum attachments are listed without URLs and resolved by position", () => {
  const body = structuredClone(fixture.posts.response);
  const post = body.posts[0];
  assert.deepEqual(postFiles(post), fixture.posts.files);
  assert.equal(postAttachment(body, 900, 1)?.url, "https://www.eduvidual.at/pluginfile.php/1/b.pdf");
  assert.equal(postAttachment(body, 900, 2), undefined);
  assert.equal(postAttachment(body, 901, 0), undefined);
  stripPostUrls(body);
  assert.equal(JSON.stringify(body).includes("pluginfile"), false);
  assert.deepEqual(postFiles(body.posts[0]), fixture.posts.files);
});
