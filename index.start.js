(() => {
    const status = document.getElementById("status");
    const message = document.getElementById("status-message");
    const hint = document.getElementById("status-hint");
    const bar = document.getElementById("status-progress");
    const details = document.getElementById("status-details");
    const errorText = document.getElementById("status-error");
    const retry = document.getElementById("status-retry");
    let finished = false;
    let latestProgress = Date.now();
    let received = 0;

    const retryUrl = new URL(location.href);
    retryUrl.searchParams.set("retry", Date.now());
    retry.href = retryUrl;
    const watchdog = setInterval(() => {
        const idle = Date.now() - latestProgress;
        if (idle >= 65000) {
            showError("加载超时。", "请重新加载，或下载离线版。", new Error("No loading progress for 65 seconds."));
        } else if (idle >= 9000) {
            hint.textContent = "暂时没有收到新数据。网络较慢时可继续等待，也可以重新加载。";
        }
    }, 1000);

    function showError(title, advice, reason) {
        if (finished) return;
        finished = true;
        clearInterval(watchdog);
        message.textContent = title;
        hint.textContent = advice;
        bar.hidden = true;
        details.hidden = !reason;
        errorText.textContent = reason ? String(reason.message || reason) : "";
    }

    function loadGame() {
        if (finished) return;
        latestProgress = Date.now();
        const missing = Engine.getMissingFeatures({ threads: false });
        if (missing.length) {
            showError("当前浏览器无法启动游戏。", "请用支持 WebGL 2 的浏览器打开，例如较新的 Chrome、Edge 或 Safari。", missing.join("；"));
            return;
        }

        bar.hidden = false;
        message.textContent = "正在下载游戏资源…";
        const engine = new Engine(GODOT_CONFIG);
        engine.startGame({
            onProgress(current, total) {
                if (finished) return;
                if (current !== received) latestProgress = Date.now();
                received = current;
                if (total > 0) {
                    bar.max = total;
                    bar.value = Math.min(total, current);
                } else {
                    bar.removeAttribute("value");
                }
                if (total > 0 && current >= total) {
                    message.textContent = "资源就绪，正在启动游戏…";
                    hint.textContent = "首次启动可能需要片刻。";
                } else {
                    const mib = (current / 1048576).toFixed(1);
                    message.textContent = total > 0
                        ? `正在下载游戏资源 · ${Math.min(99, Math.floor(current / total * 100))}%`
                        : "正在下载游戏资源…";
                    hint.textContent = `已加载 ${mib} MiB`;
                }
            },
        }).then(() => {
            if (finished) return;
            finished = true;
            clearInterval(watchdog);
            status.remove();
        }).catch(reason => {
            showError("游戏加载中断。", "请重新加载。若仍失败，可换一个网络或下载离线版。", reason);
        });
    }

    const loader = document.createElement("script");
    loader.src = "index.js?boot=2";
    loader.onload = () => {
        try { loadGame(); } catch (reason) {
            showError("游戏启动失败。", "请重新加载，或下载离线版。", reason);
        }
    };
    loader.onerror = () => showError("游戏引擎下载失败。", "检查网络后重新加载，或下载离线版。");
    document.head.appendChild(loader);
})();
