import { describe, expect, it } from "vitest";

import { password, record, testApp } from "./helpers.js";

// Lists (1.9.0) and Lessons (1.10.0): more record types, stored like the
// others.
const at = "2026-12-09T10:00:00.000Z";
const listTypes = [
  "list",
  "listItem",
  "listPart",
  "watchLog",
  "semester",
  "subject",
  "classMark",
  "lecture",
  "gradeItem",
];

async function ready() {
  const t = await testApp();
  await t.setup();
  const laptop = await t.login("laptop", "linux");
  const phone = await t.login("phone", "android");
  const push = (token: string, changes: unknown[], key?: string) =>
    t.request("POST", "/sync", {
      token,
      body: { changes },
      headers: key ? { "taskwise-key": key } : {},
    });
  const pull = (
    token: string,
    query = "since=0&include=account",
    key?: string,
  ) =>
    t.request("GET", `/sync?${query}`, {
      token,
      headers: key ? { "taskwise-key": key } : {},
    });
  return { ...t, laptop, phone, push, pull };
}

describe("lists", () => {
  it("each list type syncs between devices", async () => {
    const { laptop, phone, push, pull } = await ready();
    const pushed = await push(
      laptop,
      listTypes.map((type, i) => ({
        type,
        record: record(`r${i}`, at, { title: `${type} record` }),
      })),
    );
    expect(pushed.status).toBe(200);
    expect(pushed.body.results.map((r: any) => r.status)).toEqual(
      listTypes.map(() => "applied"),
    );
    const pulled = await pull(phone);
    expect(pulled.body.changes.map((c: any) => c.type)).toEqual(listTypes);
  });

  it("a pull says which record types the server takes", async () => {
    const { laptop, pull } = await ready();
    const last = await pull(laptop);
    expect(last.body.types).toEqual([
      "task",
      "subtask",
      "category",
      "tag",
      "taskTag",
      "reminder",
      "place",
      "setting",
      "taskTargetDevice",
      ...listTypes,
    ]);
  });

  it.each(["listItem", "subject", "gradeItem"])(
    "an encrypted account takes only sealed %s records",
    async (type) => {
      const { laptop, push, request } = await ready();
      const keyId = "0123456789abcdef0123456789abcdef";
      const wrapped = {
        v: 1,
        salt: "c2FsdA==",
        byKey: "a2V5",
        byCode: "Y29kZQ==",
      };
      const on = await request("POST", "/encryption", {
        token: laptop,
        body: { keyId, wrapped, password },
      });
      expect(on.status).toBe(200);
      const plain = await push(
        laptop,
        [{ type, record: record("i1", at, { title: "readable" }) }],
        keyId,
      );
      expect(plain.status).toBe(400);
      const sealed = await push(
        laptop,
        [{ type, record: record("i1", at, { enc: `1.${keyId}.c2VhbGVk` }) }],
        keyId,
      );
      expect(sealed.status).toBe(200);
      expect(sealed.body.results[0].status).toBe("applied");
    },
  );

  it.each(["list", "semester"])(
    "another person's %s records stay in their account",
    async (type) => {
      const t = await ready();
      await t.addAccount("Friend");
      const friend = await t.login("web", "web", {}, "Friend");
      await t.push(friend, [
        { type, record: record("l1", at, { name: "friend list" }) },
      ]);
      await t.push(t.laptop, [
        { type, record: record("l1", at, { name: "owner list" }) },
      ]);
      const mine = await t.pull(t.phone);
      expect(mine.body.changes.map((c: any) => c.record.name)).toEqual([
        "owner list",
      ]);
      const theirs = await t.pull(friend);
      expect(theirs.body.changes.map((c: any) => c.record.name)).toEqual([
        "friend list",
      ]);
    },
  );
});
