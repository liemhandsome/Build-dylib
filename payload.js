// ComboOnly payload - chay trong JS engine cua game (Cocos Creator, ES5)
// Native dieu khien qua window.__fc.enabled / window.__fc.value
(function () {
    if (window.__fc) return;
    var fc = window.__fc = { enabled: false, value: 20 };
    var cached = null;

    function findBpt(root) {
        var stack = [root];
        while (stack.length) {
            var n = stack.pop();
            if (!n) continue;
            var comps = n._components;
            if (comps) {
                for (var i = 0; i < comps.length; i++) {
                    var c = comps[i];
                    if (c && (c.__classname__ === "BlocksProducerTouch" || c.name === "BlocksProducerTouch")) return c;
                }
            }
            var ch = n._children;
            if (ch) for (var j = 0; j < ch.length; j++) stack.push(ch[j]);
        }
        return null;
    }

    function tick() {
        try {
            if (typeof cc === "undefined" || !cc.director) { setTimeout(tick, 200); return; }
            var sc = cc.director.getScene();
            if (!sc) { cached = null; setTimeout(tick, 200); return; }
            if (!cached || cached._continuousEliminateTimes === undefined) cached = findBpt(sc);
            if (cached && fc.enabled) {
                cached._continuousEliminateTimes = fc.value;   // ep combo
                cached._unEliminateTimes = 0;                  // khong reset combo
            }
        } catch (e) { cached = null; }
        setTimeout(tick, 100);
    }
    tick();
})();
