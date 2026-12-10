(() => {
  "use strict";

  const defaults = window.StreamWallDefaults || {};
  let stored = {};
  try {
    stored = JSON.parse(localStorage.getItem("streamwall.config") || "{}") || {};
  } catch (_) {
    stored = {};
  }
  const injected = window.StreamWallConfig || {};
  const config = Object.assign({}, defaults, stored, injected);

  // "system" follows macOS appearance via prefers-color-scheme; the other
  // values are forced by [data-theme] rules in dashboard.css.
  document.documentElement.dataset.theme = config.theme || "system";

  const hostname = location.hostname || "localhost";
  const origin = location.origin;

  const feeds = [
    {
      id: "twitch-landscape",
      platform: "twitch",
      channel: config.twitchChannel,
      overrideKey: "twitchLandscapeOverride",
      pageURL: `https://www.twitch.tv/${config.twitchChannel}`,
      embedURL: twitchURL(config.twitchChannel, config.twitchLandscapeOverride)
    },
    {
      id: "youtube-landscape",
      platform: "youtube",
      overrideKey: "youtubeLandscapeOverride",
      pageURL: `https://www.youtube.com/@${config.youtubeChannelHandle}/streams`,
      embedURL: youtubeURL(config.youtubeChannelID, config.youtubeLandscapeOverride)
    },
    {
      id: "youtube-portrait",
      platform: "youtube",
      overrideKey: "youtubePortraitOverride",
      pageURL: `https://www.youtube.com/@${config.youtubeChannelHandle}/streams`,
      embedURL: youtubeURL(config.youtubeChannelID, config.youtubePortraitOverride)
    }
  ];

  function twitchURL(channel, override) {
    if (override) return override;
    const params = new URLSearchParams({
      channel: channel,
      parent: hostname,
      autoplay: "true",
      muted: String(!!config.muted)
    });
    return `https://player.twitch.tv/?${params.toString()}`;
  }

  // youtu.be and watch?v= links are not embeddable; convert them to /embed/<id>.
  function normalizeYouTubeURL(raw) {
    const value = (raw || "").trim();
    if (!value) return "";
    let match = value.match(/^https?:\/\/(?:www\.)?youtu\.be\/([A-Za-z0-9_-]{11})/);
    if (match) return `https://www.youtube.com/embed/${match[1]}`;
    match = value.match(/[?&]v=([A-Za-z0-9_-]{11})/);
    if (match) return `https://www.youtube.com/embed/${match[1]}`;
    return value;
  }

  function youtubePlaybackParams(includeChannel) {
    const params = new URLSearchParams({
      autoplay: "1",
      mute: config.muted ? "1" : "0",
      playsinline: "1",
      enablejsapi: "1",
      origin: origin,
      rel: "0",
      modestbranding: "1"
    });
    if (includeChannel) params.set("channel", config.youtubeChannelID);
    return params;
  }

  function youtubeURL(channelID, override) {
    const normalized = normalizeYouTubeURL(override);
    if (normalized) {
      // Never add a channel query to a specific /embed/<videoId> URL.
      return `${normalized}${normalized.includes("?") ? "&" : "?"}${youtubePlaybackParams(false).toString()}`;
    }
    return `https://www.youtube.com/embed/live_stream?${youtubePlaybackParams(true).toString()}`;
  }

  function loadScript(src) {
    return new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = src;
      script.async = true;
      script.onload = resolve;
      script.onerror = reject;
      document.head.appendChild(script);
    });
  }

  function setStatus(feedID, text, state) {
    const pane = document.getElementById(`pane-${feedID}`);
    if (!pane) return;
    const pill = pane.querySelector("[data-role='status']");
    if (!pill) return;
    pill.textContent = text;
    pill.classList.remove("live", "offline");
    if (state) pill.classList.add(state);
    pill.insertAdjacentHTML("afterbegin", "<i></i>");
  }

  function mountIframe(feed) {
    const mount = document.getElementById(`player-${feed.id}`);
    if (!mount || mount.querySelector("iframe")) return;
    const iframe = document.createElement("iframe");
    iframe.id = `iframe-${feed.id}`;
    iframe.src = feed.embedURL;
    iframe.allow = "autoplay; fullscreen; encrypted-media; picture-in-picture";
    iframe.allowFullscreen = true;
    iframe.referrerPolicy = "origin";
    mount.appendChild(iframe);
  }

  // Twitch's rating gate requires a signed-in, first-party session, so the
  // player itself is the app's native WebView overlay. Live status cannot come
  // from that embed, but the preview-thumbnail endpoint answers honestly:
  // while live it serves a JPEG; offline it 302-redirects to a 404 placeholder.
  // The endpoint is CORS-open, and the unique cache-buster defeats the CDN's
  // redirect cache (~1h) so every probe reflects the current state.
  function watchTwitchLive(feed) {
    const channel = String(feed.channel || "").trim().toLowerCase().replace(/^@/, "");
    if (!channel) return;
    const base = `https://static-cdn.jtvnw.net/previews-ttv/live_user_${channel}-320x180.jpg`;
    const probe = async () => {
      try {
        const response = await fetch(`${base}?_=${Date.now()}`, { cache: "no-store" });
        if (response.ok && !response.url.includes("404_preview")) {
          setStatus(feed.id, "LIVE", "live");
        } else {
          setStatus(feed.id, "OFFLINE", "offline");
        }
      } catch (_) {
        // Network hiccup: keep the last shown state rather than flicker offline.
      }
    };
    probe();
    window.setInterval(probe, 30000);
  }

  // Twitch's rating gate requires a signed-in, first-party session. The app
  // overlays a native WebView on this mount; here we only report geometry.
  function setupTwitch() {
    feeds.filter((feed) => feed.platform === "twitch").forEach((feed) => {
      const mount = document.getElementById(`player-${feed.id}`);
      if (mount) mount.textContent = "";
      setStatus(feed.id, "PLAYER", null);
      watchTwitchLive(feed);
    });

    reportPaneRects();
    if (window.ResizeObserver) {
      new ResizeObserver(() => reportPaneRects()).observe(document.body);
    }
    window.addEventListener("resize", reportPaneRects);
    window.addEventListener("load", reportPaneRects);
  }

  function reportPaneRects() {
    if (!window.webkit?.messageHandlers?.streamwall) return;
    const rects = {};
    feeds.filter((feed) => feed.platform === "twitch").forEach((feed) => {
      // Report the StreamWall frame, not the inner player mount, so the native
      // WebView is sized to the visible frame the user sees.
      const pane = document.getElementById(`pane-${feed.id}`);
      const element = pane?.querySelector(".frame") || document.getElementById(`player-${feed.id}`);
      if (!element) return;
      const rect = element.getBoundingClientRect();
      rects[feed.id] = { x: rect.x, y: rect.y, width: rect.width, height: rect.height };
    });
    window.webkit.messageHandlers.streamwall.postMessage({ type: "paneRects", rects: rects });
  }

  function setupYouTube() {
    const youtubeFeeds = feeds.filter((feed) => feed.platform === "youtube");
    if (config.youtubeLiveAvailable === false) {
      youtubeFeeds.forEach((feed) => {
        const mount = document.getElementById(`player-${feed.id}`);
        if (mount) mount.textContent = "";
        setStatus(feed.id, "NO LIVE", "offline");
      });
      return;
    }
    youtubeFeeds.forEach(mountIframe);

    window.onYouTubeIframeAPIReady = () => {
      youtubeFeeds.forEach(attachYouTube);
    };

    loadScript("https://www.youtube.com/iframe_api").catch(() => {});
  }

  function attachYouTube(feed) {
    try {
      new YT.Player(`iframe-${feed.id}`, {
        events: {
          onReady: (event) => {
            // URL parameters are not always honoured by embedded players.
            if (config.muted) event.target.mute();
            else event.target.unMute();
          },
          onStateChange: (event) => {
            if (event.data === 1 || event.data === 3) setStatus(feed.id, "LIVE", "live");
            else if (event.data === 0) setStatus(feed.id, "ENDED", "offline");
          },
          onError: (event) => {
            if (event.data === 2) setStatus(feed.id, "LOADING", null);
            else setStatus(feed.id, "OFFLINE", "offline");
          }
        }
      });
    } catch (_) {
      // The iframe still renders without IFrame API status reporting.
    }
  }

  function startClock() {
    const clock = document.getElementById("clock");
    if (!clock) return;
    const tick = () => {
      const now = new Date();
      const hours = now.getHours();
      const hh = String(hours).padStart(2, "0");
      const mm = String(now.getMinutes()).padStart(2, "0");
      const ss = String(now.getSeconds()).padStart(2, "0");
      clock.textContent = `${hh}:${mm}:${ss} ${hours < 12 ? "AM" : "PM"}`;
    };
    tick();
    window.setInterval(tick, 1000);
  }

  function wireActions() {
    document.addEventListener("click", (event) => {
      const button = event.target.closest("button[data-action]");
      if (!button) return;
      const feed = feeds.find((item) => item.id === button.dataset.feed);
      switch (button.dataset.action) {
        case "popout":
          if (feed) window.open(feed.pageURL, "_blank", "noopener");
          break;
        case "reload":
          location.reload();
          break;
        case "twitch-login":
          if (window.webkit?.messageHandlers?.streamwall) {
            window.webkit.messageHandlers.streamwall.postMessage({ type: "twitchLogin" });
          } else {
            window.open("https://www.twitch.tv/login", "_blank", "noopener");
          }
          break;
        case "reload-feed":
          if (!feed) break;
          {
            const mount = document.getElementById(`player-${feed.id}`);
            if (mount) {
              mount.textContent = "";
              if (feed.platform === "youtube") {
                if (config.youtubeLiveAvailable === false) {
                  setStatus(feed.id, "NO LIVE", "offline");
                  break;
                }
                mountIframe(feed);
                if (window.YT && window.YT.Player) attachYouTube(feed);
              }
              if (feed.platform === "twitch" && window.webkit?.messageHandlers?.streamwall) {
                window.webkit.messageHandlers.streamwall.postMessage({ type: "reloadFeed", feed: feed.id });
                setStatus(feed.id, "RELOADING", null);
              } else if (feed.platform === "twitch") {
                setStatus(feed.id, "PLAYER", null);
              } else {
                setStatus(feed.id, "RELOADING", null);
              }
            }
          }
          break;
        case "twitch-dashboard":
          window.open("https://dashboard.twitch.tv/", "_blank", "noopener");
          break;
        case "youtube-studio":
          window.open("https://studio.youtube.com/", "_blank", "noopener");
          break;
        default:
          break;
      }
    });
  }

  startClock();
  wireActions();
  setupTwitch();
  setupYouTube();
})();
