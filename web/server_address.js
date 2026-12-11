// The Pages site and the WebSocket backend use separate public hostnames.
(function (root) {
  "use strict";

  var location = root.location;
  if (!location || location.hostname !== "stoneage.8bitgo.com") return;

  var params = new URLSearchParams(location.search);
  if (params.get("server")) return;

  params.set("server", "wss://stoneage-api.8bitgo.com");
  try {
    root.history.replaceState(
      root.history.state,
      "",
      location.pathname + "?" + params.toString() + location.hash
    );
  } catch (error) {
    // If history is unavailable, keep the page usable with the original URL.
  }
})(window);
