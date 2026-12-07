// Defaults for standalone use. The native StreamWall app injects
// window.StreamWallConfig at document start, which takes precedence.
window.StreamWallDefaults = Object.freeze({
  twitchChannel: "woodseeart",
  youtubeChannelID: "UCFji-npjTficSNg6BeqAM-g",
  youtubeChannelHandle: "Swift-Maestro",
  twitchLandscapeOverride: "",
  // YouTube's vertical stream key publishes a separate 9:16 video, so each
  // pane has its own public video ID.
  youtubeLandscapeOverride: "https://www.youtube.com/embed/Zzp0RwvOWDg",
  youtubePortraitOverride: "https://www.youtube.com/embed/a0W-InKxGys",
  muted: true,
  youtubeLiveAvailable: true,
  theme: "system"
});
