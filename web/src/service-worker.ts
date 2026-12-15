/// <reference lib="webworker" />
// Offline: app shell, songs and piano samples are cached per build; the cache name changes with every build.
import { version } from '$app/env';
import { assets, immutable, prerendered } from '$app/manifest';
import { self as worker } from '$app/service-worker';

const sw = worker as unknown as ServiceWorkerGlobalScope;
const CACHE = `piano-tutor-${version}`;
// paths are relative to the base path, i.e. to this worker's own folder
const ASSETS = [...immutable, ...assets, ...prerendered].map(
	(f) => new URL(f.path, sw.location.href).href
);
const KNOWN = new Set(ASSETS.map((u) => new URL(u).pathname));

sw.addEventListener('install', (event) => {
	event.waitUntil(
		caches
			.open(CACHE)
			.then((c) => c.addAll(ASSETS))
			.then(() => sw.skipWaiting())
	);
});

sw.addEventListener('activate', (event) => {
	event.waitUntil(
		caches
			.keys()
			.then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
			.then(() => sw.clients.claim())
	);
});

sw.addEventListener('fetch', (event) => {
	if (event.request.method !== 'GET') return;
	const url = new URL(event.request.url);
	if (url.origin !== sw.location.origin) return;
	event.respondWith(
		(async () => {
			const cache = await caches.open(CACHE);
			// files of this build never change: cache first
			if (KNOWN.has(url.pathname) && event.request.mode !== 'navigate') {
				const hit = await cache.match(url.pathname);
				if (hit) return hit;
			}
			// pages and anything else: network first, cache as fallback
			try {
				const res = await fetch(event.request);
				if (res.ok) cache.put(event.request, res.clone());
				return res;
			} catch {
				return (await cache.match(event.request, { ignoreSearch: true })) ?? Response.error();
			}
		})()
	);
});
