// Defaults for standalone use. The native StreamWall app injects
// window.StreamWallConfig at document start, which takes precedence.
window.StreamWallDefaults = Object.freeze({
  twitchChannel: "woodseeart",
  youtubeChannelID: "UCFji-npjTficSNg6BeqAM-g",
  twitchLandscapeOverride: "",
  twitchPortraitOverride: "",
  youtubeLandscapeOverride: "",
  youtubePortraitOverride: "",
  muted: true,
  // Twitch Dual Format picks the right rendition for the viewer. The portrait
  // pane adds a harmless hint; replace the pane URL in Settings if needed.
  verticalHint: true
});
