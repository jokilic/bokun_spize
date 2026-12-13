import type {Firestore} from "firebase-admin/firestore";
import type {Messaging} from "firebase-admin/messaging";
import {describe, expect, it, vi} from "vitest";

import {saveAndNotifySupportReply} from "../src/support-reply";

/** Provides in-memory contact and device documents for the callable's data flow */
function createReplyFixture({
  isAdmin = true,
  hasDevice = true,
  deviceLocale = "en",
  preferencesLocale,
}: {
  isAdmin?: boolean;
  hasDevice?: boolean;
  deviceLocale?: string | null;
  preferencesLocale?: string;
} = {}) {
  const documents = new Map<string, Record<string, unknown>>([
    ["users/admin", {isAdmin}],
    ["contactMessages/message", {userUid: "sender", message: "My original question\nWith more context"}],
  ]);
  const replyPath = "users/sender/notificationSupportReplies/message";
  if (preferencesLocale !== undefined) {
    documents.set("users/sender/notificationSettings/preferences", {locale: preferencesLocale});
  }

  /** Exposes the stored fields through the same methods as a document snapshot */
  function snapshot(path: string) {
    const data = documents.get(path);
    return {
      exists: data !== undefined,
      get: (field: string) => field === "reply.sentAt" ?
        (data?.reply as {sentAt?: unknown} | undefined)?.sentAt : data?.[field],
    };
  }

  /** Builds references for the user, contact and device collections used by the callable */
  function collection(path: string) {
    return {
      doc: (id: string) => ({
        path: `${path}/${id}`,
        collection: (name: string) => collection(`${path}/${id}/${name}`),
        get: async () => snapshot(`${path}/${id}`),
      }),
      where: () => ({
        orderBy: () => ({
          get: async () => ({
            docs: hasDevice ? [{
              ref: {path: "users/sender/notificationDevices/device"},
              data: () => ({fid: "sender-fid", locale: deviceLocale}),
            }] : [],
          }),
        }),
      }),
    };
  }

  const transaction = {
    get: async (reference: {path: string}) => snapshot(reference.path),
    getAll: async (...references: {path: string}[]) => references.map((reference) => snapshot(reference.path)),
    create: (reference: {path: string}, data: Record<string, unknown>) => documents.set(reference.path, data),
    update: (reference: {path: string}, data: Record<string, unknown>) => {
      const current = documents.get(reference.path) ?? {};
      if ("reply.pushStatus" in data) {
        Object.assign(current.reply as object, {pushStatus: data["reply.pushStatus"]});
      } else {
        Object.assign(current, data);
      }
    },
  };
  const firestore = {
    collection,
    runTransaction: async (operation: (value: typeof transaction) => Promise<unknown>) => operation(transaction),
  } as unknown as Firestore;

  const sendEachForMulticast = vi.fn(async () => {
    expect(documents.get(replyPath)).toMatchObject({
      text: "The answer",
      originalMessage: "My original question\nWith more context",
    });
    return {successCount: 1, responses: [{success: true}]};
  });
  const messaging = {sendEachForMulticast} as unknown as Messaging;
  return {firestore, messaging, sendEachForMulticast, documents, replyPath};
}

describe("support replies", () => {
  /** Checks the owner path, minimal push payload and idempotent retry */
  it("saves the reply before sending a generic alert and sends only once", async () => {
    const {firestore, messaging, sendEachForMulticast} = createReplyFixture();
    const first = await saveAndNotifySupportReply(firestore, messaging, "admin", {messageId: "message", text: "The answer"});
    const second = await saveAndNotifySupportReply(firestore, messaging, "admin", {messageId: "message", text: "Different answer"});

    expect(first).toEqual({text: "The answer", pushStatus: "accepted"});
    expect(second).toEqual(first);
    expect(sendEachForMulticast).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({
      fids: ["sender-fid"],
      notification: {title: "Reply from support", body: "View in your notifications"},
      data: {type: "supportReply", route: "account", sentAt: expect.any(String)},
    }));
  });

  /** Checks the language used when device and preference locales are available or missing */
  it.each([
    {deviceLocale: "en", preferencesLocale: "hr", title: "Reply from support"},
    {deviceLocale: null, preferencesLocale: "en", title: "Reply from support"},
    {deviceLocale: null, preferencesLocale: "hr", title: "Odgovor od podrške"},
    {deviceLocale: null, preferencesLocale: undefined, title: "Odgovor od podrške"},
  ])("sends $title with device locale $deviceLocale and preference $preferencesLocale", async ({
    deviceLocale,
    preferencesLocale,
    title,
  }) => {
    const {firestore, messaging, sendEachForMulticast} = createReplyFixture({deviceLocale, preferencesLocale});

    await expect(saveAndNotifySupportReply(
      firestore, messaging, "admin", {messageId: "message", text: "The answer"},
    )).resolves.toEqual({text: "The answer", pushStatus: "accepted"});
    expect(sendEachForMulticast).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({
      notification: expect.objectContaining({title}),
    }));
  });

  /** Rejects a caller without the server-side admin flag */
  it("blocks non-admin replies before saving or sending anything", async () => {
    const {firestore, messaging, sendEachForMulticast, documents, replyPath} = createReplyFixture({isAdmin: false});

    await expect(saveAndNotifySupportReply(
      firestore, messaging, "admin", {messageId: "message", text: "The answer"},
    )).rejects.toMatchObject({code: "permission-denied"});
    expect(documents.has(replyPath)).toBe(false);
    expect(sendEachForMulticast).not.toHaveBeenCalled();
  });

  /** Keeps the reply available in history when the recipient cannot receive push */
  it("saves the reply for users without an active device", async () => {
    const {firestore, messaging, sendEachForMulticast, documents, replyPath} = createReplyFixture({hasDevice: false});

    await expect(saveAndNotifySupportReply(
      firestore, messaging, "admin", {messageId: "message", text: "The answer"},
    )).resolves.toEqual({text: "The answer", pushStatus: "noDevices"});
    expect(documents.get(replyPath)?.text).toBe("The answer");
    expect(sendEachForMulticast).not.toHaveBeenCalled();
  });
});
