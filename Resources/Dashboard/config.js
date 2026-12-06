// Defaults for standalone use. The native StreamWall app injects
// window.StreamWallConfig at document start, which takes precedence.
window.StreamWallDefaults = Object.freeze({
  twitchChannel: "woodseeart",
  youtubeChannelID: "UCFji-npjTficSNg6BeqAM-g",
  twitchLandscapeOverride: "",
  // One YouTube broadcast with two encoder keys (main + vertical), so both
  // panes use the same public video ID. No separate vertical video exists.
  youtubeLandscapeOverride: "https://www.youtube.com/embed/Zzp0RwvOWDg",
  youtubePortraitOverride: "https://www.youtube.com/embed/Zzp0RwvOWDg",
  muted: true
});
