const SHELL_CACHE = "volunteer-app-shell-v1";
const API_CACHE = "volunteer-api-v1";
const DATABASE_NAME = "volunteer-offline-v1";
const DATABASE_VERSION = 1;
const OUTBOX_STORE = "outbox";
const SHELL_FILES = [
  "/",
  "/index.html",
  "/style.css",
  "/bundle.js",
  "/manifest.webmanifest",
  "/favicon.ico",
  "/icon.svg",
  "/apple-touch-icon.png",
  "/icons/icon-192.png",
  "/icons/icon-512.png"
];

let syncPromise;

self.addEventListener("install", event => {
  event.waitUntil(
    caches.open(SHELL_CACHE)
      .then(cache => cache.addAll(SHELL_FILES))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(
        keys
          .filter(key => key.startsWith("volunteer-app-shell-") && key !== SHELL_CACHE)
          .map(key => caches.delete(key))
      ))
      .then(() => self.clients.claim())
      .then(() => broadcastStatus())
  );
});

self.addEventListener("fetch", event => {
  const request = event.request;
  const url = new URL(request.url);

  if (request.method === "GET" && isSupportedApiOrigin(url) && url.pathname.startsWith("/api/")) {
    if (isCacheableApiRequest(url)) {
      event.respondWith(networkFirstApi(request));
    }
    return;
  }

  if (request.method === "GET" && url.origin === self.location.origin) {
    if (request.mode === "navigate") {
      event.respondWith(networkFirstPage(request));
      return;
    }

    if (url.pathname.startsWith("/")) {
      event.respondWith(cacheFirstAsset(request));
    }
    return;
  }

  if (isSupportedMutation(request, url)) {
    event.respondWith(handleMutation(request));
  }
});

self.addEventListener("sync", event => {
  if (event.tag === "volunteer-offline-sync") {
    event.waitUntil(syncOutbox(true));
  }
});

self.addEventListener("message", event => {
  if (event.data && event.data.type === "GET_STATUS") {
    event.waitUntil(sendStatus(event.source));
  }

  if (event.data && event.data.type === "SYNC_NOW") {
    event.waitUntil(syncOutbox(Boolean(event.data.automatic)));
  }
});

function isCacheableApiRequest(url) {
  const pathname = url.pathname;
  const offset = url.searchParams.get("offset");

  if (/^\/api\/summary\/volunteer-hours\/\d+$/.test(pathname)) {
    return true;
  }

  if ([
    "/api/volunteers",
    "/api/seat-periods",
    "/api/activities",
    "/api/record-settings/default-year",
    "/api/summary/volunteer-hours",
    "/api/summary/daily-hours",
    "/api/summary/activity-rankings",
    "/api/daily-activities/count",
    "/api/hour-records/count"
  ].includes(pathname)) {
    return true;
  }

  return (
    pathname === "/api/daily-activities" &&
    (offset === null || offset === "0") &&
    (url.searchParams.get("limit") === null || url.searchParams.get("limit") === "20")
  ) || (
    pathname === "/api/hour-records" &&
    (offset === null || offset === "0") &&
    (url.searchParams.get("limit") === null || url.searchParams.get("limit") === "20") &&
    !url.searchParams.has("volunteerIds") &&
    !url.searchParams.has("activityIds")
  );
}

function isSupportedApiOrigin(url) {
  return url.origin === "http://127.0.0.1:8080" ||
    url.origin === "https://volunteer-record-system.onrender.com";
}

function isSupportedMutation(request, url) {
  if (!isSupportedApiOrigin(url)) {
    return false;
  }

  return (
    (request.method === "POST" && url.pathname === "/api/hour-record") ||
    (request.method === "POST" && url.pathname === "/api/daily-activity") ||
    (request.method === "PATCH" && /^\/api\/volunteer\/\d+\/seat\/[^/]+$/.test(url.pathname))
  );
}

async function networkFirstPage(request) {
  try {
    const response = await fetchWithTimeout(request, 12000);
    if (!isServerError(response.status)) {
      return response;
    }

    const cache = await caches.open(SHELL_CACHE);
    return await cache.match("/index.html") || response;
  } catch (error) {
    const cache = await caches.open(SHELL_CACHE);
    const cachedPage = await cache.match("/index.html");
    if (cachedPage) {
      return cachedPage;
    }
    throw error;
  }
}

async function cacheFirstAsset(request) {
  const cache = await caches.open(SHELL_CACHE);
  const cachedAsset = await cache.match(request);
  if (cachedAsset) {
    return cachedAsset;
  }

  const response = await fetch(request);
  if (response.ok) {
    await cache.put(request, response.clone());
  }
  return response;
}

async function networkFirstApi(request) {
  const cache = await caches.open(API_CACHE);
  const cacheKey = cacheKeyFor(request);
  try {
    const response = await fetchWithTimeout(request, 12000);
    if (response.ok) {
      await cache.put(cacheKey, await responseWithCacheTime(response));
      if (url.pathname.startsWith("/api/summary/")) {
        await broadcastStatus();
      }
      return response;
    }

    if (isServerError(response.status)) {
      const cachedResponse = await cache.match(cacheKey);
      if (cachedResponse) {
        return markCachedResponse(cachedResponse);
      }
    }
    return response;
  } catch (error) {
    const cachedResponse = await cache.match(cacheKey);
    if (cachedResponse) {
      return markCachedResponse(cachedResponse);
    }
    throw error;
  }
}

function cacheKeyFor(request) {
  const url = new URL(request.url);
  return new Request(self.location.origin + url.pathname + url.search);
}

async function responseWithCacheTime(response) {
  const headers = new Headers(response.headers);
  headers.set("X-Offline-Cache-Timestamp", new Date().toISOString());
  return new Response(await response.clone().arrayBuffer(), {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

async function markCachedResponse(response) {
  const headers = new Headers(response.headers);
  headers.set("X-Offline-Cached", "true");
  return new Response(await response.arrayBuffer(), {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

function isTemporaryServerFailure(status) {
  return status === 502 || status === 503 || status === 504;
}

function isServerError(status) {
  return status >= 500 && status <= 599;
}

async function handleMutation(request) {
  const operation = await createOperation(request);
  const onlineRequest = requestWithOperationHeaders(request, operation);

  try {
    const response = await fetchWithTimeout(onlineRequest, 12000);
    if (!isTemporaryServerFailure(response.status)) {
      return response;
    }
  } catch (error) {
    console.info("API 暫時無法連線，將操作加入離線佇列。", error);
  }

  try {
    await enqueueOperation(operation);
    try {
      await applyLocalMutation(operation);
    } catch (error) {
      console.error("離線操作已保存，但更新本機快照失敗：", error);
    }
    await registerBackgroundSync();
    await broadcastStatus();
    return queuedResponse();
  } catch (error) {
    console.error("無法保存離線操作：", error);
    return new Response(JSON.stringify({
      success: false,
      message: "無法保存離線資料，請確認裝置儲存空間後重試。",
      data: null
    }), {
      status: 507,
      headers: { "Content-Type": "application/json; charset=utf-8" }
    });
  }
}

async function fetchWithTimeout(request, timeoutMilliseconds) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMilliseconds);
  try {
    return await fetch(request, { signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function createOperation(request) {
  const url = new URL(request.url);
  const body = await request.clone().text();
  const data = body ? JSON.parse(body) : {};
  const operationId = createUuid();
  const modifiedAt = new Date().toISOString();
  let dedupeKey = null;

  if (url.pathname === "/api/daily-activity" && data.activityDate) {
    dedupeKey = "daily:" + data.activityDate;
  } else {
    const seatMatch = url.pathname.match(/^\/api\/volunteer\/(\d+)\/seat\/([^/]+)$/);
    if (seatMatch) {
      dedupeKey = "seat:" + seatMatch[1] + ":" + seatMatch[2];
    }
  }

  return {
    id: operationId,
    operationId,
    url: request.url,
    method: request.method,
    headers: Array.from(request.headers.entries()),
    body,
    createdAt: modifiedAt,
    modifiedAt,
    dedupeKey,
    error: null,
    data
  };
}

function requestWithOperationHeaders(request, operation) {
  const headers = new Headers(request.headers);
  headers.set("X-Offline-Operation-Id", operation.operationId);
  headers.set("X-Client-Modified-At", operation.modifiedAt);
  return new Request(request, { headers });
}

function queuedResponse() {
  return new Response(JSON.stringify({
    success: true,
    message: "已儲存在本機，將於連線恢復後自動同步。",
    data: null
  }), {
    status: 200,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "X-Offline-Queued": "true"
    }
  });
}

async function enqueueOperation(operation) {
  const database = await openDatabase();
  await new Promise((resolve, reject) => {
    const transaction = database.transaction(OUTBOX_STORE, "readwrite");
    const store = transaction.objectStore(OUTBOX_STORE);

    if (operation.dedupeKey) {
      const request = store.getAll();
      request.onsuccess = () => {
        request.result
          .filter(item => item.dedupeKey === operation.dedupeKey)
          .forEach(item => store.delete(item.id));
        store.put(operation);
      };
      request.onerror = () => reject(request.error);
    } else {
      store.put(operation);
    }

    transaction.oncomplete = resolve;
    transaction.onerror = () => reject(transaction.error);
    transaction.onabort = () => reject(transaction.error);
  });
  database.close();
}

async function applyLocalMutation(operation) {
  const url = new URL(operation.url);
  const cache = await caches.open(API_CACHE);

  if (url.pathname === "/api/daily-activity") {
    await patchDailyActivity(cache, operation.data, operation.modifiedAt);
    return;
  }

  if (url.pathname === "/api/hour-record") {
    await patchHourRecord(cache, operation.data, operation.modifiedAt);
    return;
  }

  const seatMatch = url.pathname.match(/^\/api\/volunteer\/(\d+)\/seat\/([^/]+)$/);
  if (seatMatch) {
    await patchVolunteerSeat(cache, Number(seatMatch[1]), seatMatch[2], operation.data, operation.modifiedAt);
  }
}

async function patchCachedJson(cache, path, update) {
  const request = new Request(self.location.origin + path);
  const response = await cache.match(request);
  if (!response) {
    return;
  }

  const payload = await response.json();
  const updatedPayload = update(payload);
  if (updatedPayload === null) {
    return;
  }

  const headers = new Headers(response.headers);
  headers.set("Content-Type", "application/json; charset=utf-8");
  await cache.put(request, new Response(JSON.stringify(updatedPayload), {
    status: 200,
    headers
  }));
}

async function patchVolunteerSeat(cache, volunteerId, period, seat, modifiedAt) {
  await patchCachedJson(cache, "/api/volunteers", payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }

    payload.data = payload.data.map(volunteer => {
      if (volunteer.id !== volunteerId) {
        return volunteer;
      }

      const seats = volunteer.seats.filter(assignment => assignment.period !== period);
      if (seat.row !== null && seat.col !== null) {
        seats.push({ period, seat: { row: seat.row, col: seat.col } });
      }
      return { ...volunteer, seats };
    });
    return payload;
  });

  const periods = await readCachedData(cache, "/api/seat-periods");
  if (periods && periods[0] && periods[0].id === period) {
    await patchCachedJson(cache, "/api/summary/volunteer-hours", payload => {
      if (!payload.success || !Array.isArray(payload.data)) {
        return null;
      }

      payload.data = payload.data.map(summary => summary.volunteerId === volunteerId
        ? { ...summary, seatRow: seat.row, seatCol: seat.col }
        : summary);
      return payload;
    });
  }
}

async function patchDailyActivity(cache, activity, modifiedAt) {
  const pagePath = "/api/daily-activities?offset=0&limit=20";
  let canIncrementCount = false;
  await patchCachedJson(cache, pagePath, payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }

    const existing = payload.data.findIndex(item => item.activityDate === activity.activityDate);
    const saved = {
      activityDate: activity.activityDate,
      description: activity.description.trim(),
      updatedAt: modifiedAt
    };
    if (existing >= 0) {
      payload.data[existing] = saved;
    } else {
      payload.data.unshift(saved);
      payload.data.sort((left, right) => right.activityDate.localeCompare(left.activityDate));
      payload.data = payload.data.slice(0, 20);
      const lastVisibleDate = payload.data[payload.data.length - 1].activityDate;
      canIncrementCount = payload.data.length < 20 || activity.activityDate >= lastVisibleDate;
    }
    return payload;
  });

  if (canIncrementCount) {
    await patchCachedJson(cache, "/api/daily-activities/count", payload => {
      if (payload.success && typeof payload.data === "number") {
        payload.data += 1;
        return payload;
      }
      return null;
    });
  }

  await patchCachedJson(cache, "/api/summary/daily-hours", payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }
    payload.data = payload.data.map(total => total.activityDate === activity.activityDate
      ? { ...total, dailyActivityDescription: activity.description.trim() }
      : total);
    return payload;
  });
}

async function patchHourRecord(cache, record, modifiedAt) {
  const activities = await readCachedData(cache, "/api/activities");
  const volunteers = await readCachedData(cache, "/api/volunteers");
  if (!activities || !volunteers) {
    return;
  }

  const activity = activities.find(item => item.id === record.activityId);
  if (!activity) {
    return;
  }

  const historyPath = "/api/hour-records?offset=0&limit=20";
  const cachedRecords = await readCachedData(cache, historyPath) || [];
  const isInt32 = value =>
    Number.isInteger(value) && value >= -2_147_483_648 && value <= 2_147_483_647;
  const usedIds = new Set(
    cachedRecords
      .filter(item => isInt32(item.id))
      .map(item => item.id)
  );
  let temporaryId = -(Date.now() % 2_000_000_000 || 1);
  const nextTemporaryId = () => {
    while (usedIds.has(temporaryId)) {
      temporaryId = temporaryId <= -2_000_000_000 ? -1 : temporaryId - 1;
    }
    const id = temporaryId;
    usedIds.add(id);
    temporaryId = temporaryId <= -2_000_000_000 ? -1 : temporaryId - 1;
    return id;
  };
  const normalizedRecords = cachedRecords.map(item =>
    isInt32(item.id) ? item : { ...item, id: nextTemporaryId() }
  );
  const volunteerIds = Array.from(new Set(record.volunteerIds || []));
  const rows = volunteerIds.map(volunteerId => {
    const volunteer = volunteers.find(item => item.id === volunteerId);
    if (!volunteer) {
      return null;
    }

    return {
      id: nextTemporaryId(),
      activityId: record.activityId,
      activityName: activity.name,
      activityType: record.activityType,
      tagColor: activity.tagColor,
      activityDate: record.activityDate,
      volunteerId,
      volunteerName: volunteer.name,
      hours: record.hours,
      note: record.note || "",
      createdAt: modifiedAt
    };
  }).filter(Boolean);

  await patchCachedJson(cache, historyPath, payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }
    payload.data = rows.concat(normalizedRecords).slice(0, 20);
    return payload;
  });

  await patchCachedJson(cache, "/api/hour-records/count", payload => {
    if (payload.success && typeof payload.data === "number") {
      payload.data += rows.length;
      return payload;
    }
    return null;
  });

  await patchSummary(cache, record, volunteerIds, volunteers, activity);
}

async function readCachedData(cache, path) {
  const response = await cache.match(new Request(self.location.origin + path));
  if (!response) {
    return null;
  }
  const payload = await response.json();
  return payload.success && Array.isArray(payload.data) ? payload.data : null;
}

async function patchSummary(cache, record, volunteerIds, volunteers, activity) {
  const teaching = record.activityType === "TEACHING" &&
    !["品格教育", "討論", "深聊"].includes(activity.name);
  const virtue = ["品格教育", "討論", "深聊"].includes(activity.name);
  const interaction = ["COMPANION_READING", "PLAY", "DAILY_INTERACTION"].includes(record.activityType);
  const passive = record.activityType === "PASSIVE" && activity.name !== "旁聽訓話";
  const dailyInteraction = record.activityType === "DAILY_INTERACTION";

  await patchCachedJson(cache, "/api/summary/volunteer-hours", payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }
    payload.data = payload.data.map(summary => {
      if (!volunteerIds.includes(summary.volunteerId)) {
        return summary;
      }
      return {
        ...summary,
        teachingHours: summary.teachingHours + (teaching ? record.hours : 0),
        virtueHours: summary.virtueHours + (virtue ? record.hours : 0),
        interactionHours: summary.interactionHours + (interaction ? record.hours : 0),
        passiveHours: summary.passiveHours + (passive ? record.hours : 0),
        dailyInteractionHours: summary.dailyInteractionHours + (dailyInteraction ? record.hours : 0),
        totalHours: summary.totalHours + record.hours
      };
    });
    return payload;
  });

  const dailyPath = "/api/summary/daily-hours";
  await patchCachedJson(cache, dailyPath, payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }
    const day = payload.data.find(item => item.activityDate === record.activityDate);
    if (day) {
      day.totalHours += record.hours * volunteerIds.length;
    } else {
      payload.data.push({
        activityDate: record.activityDate,
        totalHours: record.hours * volunteerIds.length,
        dailyActivityDescription: null
      });
      payload.data.sort((left, right) => left.activityDate.localeCompare(right.activityDate));
    }
    return payload;
  });

  await patchCachedJson(cache, "/api/summary/activity-rankings", payload => {
    if (!payload.success || !Array.isArray(payload.data)) {
      return null;
    }
    let ranking = payload.data.find(item => item.activityId === record.activityId);
    if (!ranking) {
      ranking = {
        activityType: record.activityType,
        activityId: record.activityId,
        activityName: activity.name,
        sortOrder: activity.sortOrder || 0,
        topVolunteers: []
      };
      payload.data.push(ranking);
    }
    ranking.topVolunteers = updateRankedVolunteers(
      ranking.topVolunteers,
      volunteers,
      volunteerIds,
      record.hours
    );
    payload.data.sort((left, right) =>
      activityTypeOrder(left.activityType) - activityTypeOrder(right.activityType) ||
      left.sortOrder - right.sortOrder ||
      left.activityId - right.activityId
    );
    return payload;
  });
}

function activityTypeOrder(type) {
  const order = {
    TEACHING: 1,
    COMPANION_READING: 2,
    PLAY: 3,
    DAILY_INTERACTION: 4,
    PASSIVE: 5
  };
  return order[type] || 6;
}

function updateRankedVolunteers(ranked, volunteers, volunteerIds, hours) {
  const totals = new Map((ranked || []).map(item => [item.volunteerId, item]));
  volunteerIds.forEach(volunteerId => {
    const existing = totals.get(volunteerId);
    const volunteer = volunteers.find(item => item.id === volunteerId);
    if (existing) {
      totals.set(volunteerId, { ...existing, hours: existing.hours + hours });
    } else if (volunteer) {
      totals.set(volunteerId, {
        volunteerId,
        volunteerName: volunteer.name,
        hours
      });
    }
  });
  return Array.from(totals.values())
    .sort((left, right) => right.hours - left.hours || left.volunteerId - right.volunteerId)
    .slice(0, 5);
}

async function syncOutbox(automatic = false) {
  if (syncPromise) {
    return syncPromise;
  }

  syncPromise = performSync(automatic);
  try {
    await broadcastStatus();
    await syncPromise;
  } finally {
    syncPromise = null;
    await broadcastStatus();
  }
}

async function performSync(automatic) {
  const operations = await readOutbox();
  operations.sort((left, right) => left.createdAt.localeCompare(right.createdAt));

  for (const operation of operations) {
    if (automatic && operation.error && !operation.retryAfter) {
      continue;
    }
    if (automatic && operation.retryAfter && operation.retryAfter > Date.now()) {
      continue;
    }

    if (!automatic) {
      operation.error = null;
      operation.retryAfter = null;
    }

    const request = queuedRequest(operation);
    try {
      const response = await fetchWithTimeout(request, 12000);
      if (response.ok) {
        await deleteOperation(operation.id);
        continue;
      }

      operation.error = await responseError(response);
      operation.retryAfter = isTemporaryServerFailure(response.status)
        ? Date.now() + 30000
        : null;
      await updateOperation(operation);
      if (isTemporaryServerFailure(response.status)) {
        continue;
      }
    } catch (error) {
      operation.error = error instanceof Error ? error.message : String(error);
      operation.retryAfter = Date.now() + 30000;
      await updateOperation(operation);
    }
  }
}

function queuedRequest(operation) {
  const headers = new Headers(operation.headers);
  headers.set("X-Offline-Operation-Id", operation.operationId);
  headers.set("X-Client-Modified-At", operation.modifiedAt);
  return new Request(operation.url, {
    method: operation.method,
    headers,
    body: operation.body
  });
}

async function responseError(response) {
  try {
    const payload = await response.clone().json();
    return payload.message || `同步失敗（HTTP ${response.status}）`;
  } catch {
    return `同步失敗（HTTP ${response.status}）`;
  }
}

async function registerBackgroundSync() {
  try {
    const registration = await self.registration;
    if (registration.sync) {
      await registration.sync.register("volunteer-offline-sync");
    }
  } catch (error) {
    console.info("此瀏覽器無法註冊背景同步，將於下次開啟或連線時重試。", error);
  }
}

async function sendStatus(client) {
  const status = await getStatus();
  if (client) {
    client.postMessage(status);
    return;
  }
  await broadcastStatus(status);
}

async function broadcastStatus(knownStatus) {
  const status = knownStatus || await getStatus();
  const clients = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
  clients.forEach(client => client.postMessage(status));
}

async function getStatus() {
  const operations = await readOutbox();
  const failedOperation = operations.find(operation => operation.error);
  const pendingCount = operations.reduce((count, operation) => {
    const pathname = new URL(operation.url).pathname;
    return count + (
      pathname === "/api/hour-record"
        ? Math.max(1, (operation.data.volunteerIds || []).length)
        : 1
    );
  }, 0);
  return {
    type: "OFFLINE_STATUS",
    pendingCount,
    syncing: Boolean(syncPromise),
    lastError: failedOperation ? failedOperation.error : null,
    snapshotAt: await getLatestSnapshotAt()
  };
}

async function getLatestSnapshotAt() {
  const cache = await caches.open(API_CACHE);
  const requests = await cache.keys();
  let latest = "";

  for (const request of requests) {
    if (!new URL(request.url).pathname.startsWith("/api/summary/")) {
      continue;
    }
    const response = await cache.match(request);
    const timestamp = response && response.headers.get("X-Offline-Cache-Timestamp");
    if (timestamp && timestamp > latest) {
      latest = timestamp;
    }
  }
  return latest;
}

async function readOutbox() {
  const database = await openDatabase();
  const operations = await new Promise((resolve, reject) => {
    const transaction = database.transaction(OUTBOX_STORE, "readonly");
    const request = transaction.objectStore(OUTBOX_STORE).getAll();
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  database.close();
  return operations;
}

async function updateOperation(operation) {
  await writeOperation(store => store.put(operation));
}

async function deleteOperation(id) {
  await writeOperation(store => store.delete(id));
}

async function writeOperation(write) {
  const database = await openDatabase();
  await new Promise((resolve, reject) => {
    const transaction = database.transaction(OUTBOX_STORE, "readwrite");
    write(transaction.objectStore(OUTBOX_STORE));
    transaction.oncomplete = resolve;
    transaction.onerror = () => reject(transaction.error);
    transaction.onabort = () => reject(transaction.error);
  });
  database.close();
}

function openDatabase() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE_NAME, DATABASE_VERSION);
    request.onupgradeneeded = () => {
      const database = request.result;
      if (!database.objectStoreNames.contains(OUTBOX_STORE)) {
        database.createObjectStore(OUTBOX_STORE, { keyPath: "id" });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

function createUuid() {
  if (self.crypto && self.crypto.randomUUID) {
    return self.crypto.randomUUID();
  }
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, character => {
    const random = Math.random() * 16 | 0;
    return (character === "x" ? random : (random & 0x3 | 0x8)).toString(16);
  });
}
