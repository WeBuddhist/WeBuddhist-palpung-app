// iPhone plays sound only from an audio element that a tap has touched. The app
// makes its players later, once the sound has loaded, so they stay silent.
// Each tap therefore gets a few elements ready, and the app's next players use
// those. (Howler.js does the same.)
(function () {
  var READY = 4;
  var ready = [];
  var create = document.createElement;

  document.createElement = function (name) {
    if (String(name).toLowerCase() === 'audio' && ready.length) {
      return ready.shift();
    }
    return create.apply(document, arguments);
  };

  function getReady() {
    while (ready.length < READY) {
      var audio = create.call(document, 'audio');
      audio.load();
      ready.push(audio);
    }
  }
  ['touchend', 'click', 'keydown'].forEach(function (name) {
    window.addEventListener(name, getReady, { capture: true, passive: true });
  });
})();
