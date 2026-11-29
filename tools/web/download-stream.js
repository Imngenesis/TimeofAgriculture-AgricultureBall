	const DOWNLOAD_IDLE_MS = 22000;

	function getTrackedResponse(response, status, transfer) {
		const reader = response.body.getReader();
		return new Response(new ReadableStream({
			async pull(controller) {
				try {
					const { done, value } = await reader.read();
					if (done) {
						transfer.clearTimeout();
						status.done = true;
						controller.close();
						return;
					}
					transfer.resetTimeout();
					status.loaded += value.length;
					controller.enqueue(value);
				} catch (error) {
					transfer.clearTimeout();
					controller.error(transfer.errorFor(error));
				}
			},
			cancel(reason) {
				transfer.clearTimeout();
				return reader.cancel(reason);
			},
		}), { headers: response.headers });
	}

	async function loadFetch(file, tracker, fileSize, raw) {
		const status = { total: fileSize || 0, loaded: 0, done: false };
		tracker[file] = status;
		const abort = new AbortController();
		let timer;
		const transfer = {
			clearTimeout() { clearTimeout(timer); },
			resetTimeout() {
				transfer.clearTimeout();
				timer = setTimeout(() => abort.abort(), DOWNLOAD_IDLE_MS);
			},
			errorFor(error) {
				return abort.signal.aborted ? new Error(`${file}：${DOWNLOAD_IDLE_MS / 1000} 秒没有收到数据`) : error;
			},
		};
		transfer.resetTimeout();

		try {
			const response = await fetch(file, { signal: abort.signal });
			if (!response.ok) throw new Error(`${file}：HTTP ${response.status}`);
			if (!response.body) throw new Error(`${file}：未收到文件数据`);
			transfer.resetTimeout();
			const tracked = getTrackedResponse(response, status, transfer);
			return raw ? tracked : await tracked.arrayBuffer();
		} catch (error) {
			transfer.clearTimeout();
			throw transfer.errorFor(error);
		}
	}
