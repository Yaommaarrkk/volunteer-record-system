export const subscribeOfflineStatus = notify => () => {
  let pendingCount = 0;
  let isOnline = navigator.onLine;
  let isSyncing = false;
  let lastError = "";
  let snapshotAt = "";

  const publish = () => notify(
    pendingCount
  )(
    isOnline
  )(
    isSyncing
  )(
    lastError
  )(
    snapshotAt
  )();

  const requestStatus = () => {
    const worker = navigator.serviceWorker && (
      navigator.serviceWorker.controller
      || navigator.serviceWorker.getRegistration().then(registration => registration && registration.active)
    );

    if (worker && typeof worker.postMessage === "function") {
      worker.postMessage({ type: "GET_STATUS" });
    } else if (worker && typeof worker.then === "function") {
      worker.then(activeWorker => {
        if (activeWorker) {
          activeWorker.postMessage({ type: "GET_STATUS" });
        }
      });
    }
  };

  const requestSync = () => {
    if (!navigator.serviceWorker) {
      return;
    }

    const controller = navigator.serviceWorker.controller;
    if (controller) {
      controller.postMessage({ type: "SYNC_NOW" });
      return;
    }

    navigator.serviceWorker.getRegistration().then(registration => {
      if (registration && registration.active) {
        registration.active.postMessage({ type: "SYNC_NOW" });
      }
    });
  };

  const requestAutomaticSync = () => {
    if (!navigator.serviceWorker) {
      return;
    }

    const send = worker => {
      if (worker) {
        worker.postMessage({ type: "SYNC_NOW", automatic: true });
      }
    };

    if (navigator.serviceWorker.controller) {
      send(navigator.serviceWorker.controller);
    } else {
      navigator.serviceWorker.getRegistration().then(registration => send(registration && registration.active));
    }
  };

  const handleMessage = event => {
    const status = event.data;
    if (!status || status.type !== "OFFLINE_STATUS") {
      return;
    }

    pendingCount = Number.isFinite(status.pendingCount) ? status.pendingCount : 0;
    isSyncing = Boolean(status.syncing);
    lastError = typeof status.lastError === "string" ? status.lastError : "";
    snapshotAt = typeof status.snapshotAt === "string" ? status.snapshotAt : "";
    publish();
  };

  const handleOnline = () => {
    isOnline = true;
    publish();
    requestAutomaticSync();
    requestStatus();
  };

  const handleOffline = () => {
    isOnline = false;
    publish();
  };

  const handleControllerChange = () => requestStatus();

  if (navigator.serviceWorker) {
    navigator.serviceWorker.addEventListener("message", handleMessage);
    navigator.serviceWorker.addEventListener("controllerchange", handleControllerChange);
  }
  window.addEventListener("online", handleOnline);
  window.addEventListener("offline", handleOffline);
  requestStatus();
  if (isOnline) {
    requestAutomaticSync();
  }
  const retryTimer = window.setInterval(() => {
    if (navigator.onLine) {
      requestAutomaticSync();
    }
  }, 30000);
  publish();

  return () => {
    if (navigator.serviceWorker) {
      navigator.serviceWorker.removeEventListener("message", handleMessage);
      navigator.serviceWorker.removeEventListener("controllerchange", handleControllerChange);
    }
    window.removeEventListener("online", handleOnline);
    window.removeEventListener("offline", handleOffline);
    window.clearInterval(retryTimer);
  };
};

export const requestOfflineSync = () => {
  if (!navigator.serviceWorker) {
    return;
  }

  const send = worker => {
    if (worker) {
      worker.postMessage({ type: "SYNC_NOW" });
    }
  };

  if (navigator.serviceWorker.controller) {
    send(navigator.serviceWorker.controller);
  } else {
    navigator.serviceWorker.getRegistration().then(registration => send(registration && registration.active));
  }
};

export const formatSnapshotTimestamp = value => {
  if (!value) {
    return "";
  }

  const date = new Date(value);
  if (Number.isNaN(date.getTime())) {
    return value;
  }

  return new Intl.DateTimeFormat("zh-TW", {
    dateStyle: "medium",
    timeStyle: "short"
  }).format(date);
};
