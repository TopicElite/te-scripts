import './style/fonts.css'
import './style/main.css'

import Vue from "vue";
import App from "./App.vue";
import { fetchNui } from "./utils.js";

// class="te" belongs on the <body>, otherwise the base font and the scrollbars of the
// design system do not apply. index.html already sets it; this line only makes sure.
document.body.classList.add('te');

Vue.config.productionTip = false;

// Texts come from public/js/te-i18n.js (window.TEI18n), loaded before the bundle. The
// language is kept reactive here so every template that calls $t() redraws when Lua
// reports the language.
const i18n = window.TEI18n;
const language = Vue.observable({
  code: i18n ? i18n.language() : "en",
  locale: i18n ? i18n.locale() : "en-US",
});

if (i18n) {
  i18n.onChange((code) => {
    language.code = code;
    language.locale = i18n.locale();
  });
}

Vue.prototype.$language = language;
Vue.prototype.$t = function (key, params) {
  // Reading code makes the calling render or computed depend on the language.
  return language.code && i18n ? i18n.t(key, params) : key;
};

// <te-icon name="house" /> draws an icon of the shared set (te-ui/te-icons.js). The size
// comes from the container: the span and its svg fill it.
Vue.component("te-icon", {
  functional: true,
  props: { name: { type: String, required: true } },
  render(h, { props, data }) {
    const svg = window.TEIcons ? window.TEIcons.get(props.name) : "";
    return h("span", {
      ...data,
      staticClass: ["hs-icon", data.staticClass].filter(Boolean).join(" "),
      attrs: { ...(data.attrs || {}), "aria-hidden": "true" },
      domProps: { innerHTML: svg },
    });
  },
});

// Theme of the in-game UI from te_bridge: TEUI applies it to the page, the revision makes
// money and numbers redraw. The page asks once it is loaded; Lua pushes later changes.
const theme = Vue.observable({ revision: 0 });
Vue.prototype.$theme = theme;

if (window.TEUI) {
  window.TEUI.listen();
  window.addEventListener("message", (event) => {
    if (event.data && event.data.action === "te:theme") theme.revision++;
  });

  const askTheme = (tries) => {
    fetchNui("housing/getTheme").then((value) => {
      if (value && typeof value === "object") {
        window.TEUI.theme(value);
        theme.revision++;
      } else if (tries > 0 && typeof window.GetParentResourceName === "function") {
        setTimeout(() => askTheme(tries - 1), 2000);
      }
    });
  };
  askTheme(5);
}

new Vue({
  render: (h) => h(App),
}).$mount("#app");

// The scripts of index.html (menu, input, builder, creator, camera) listen by now as well.
if (window.TEUI) window.TEUI.ready();
