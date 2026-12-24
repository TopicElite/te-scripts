module.exports = {
    productionSourceMap: false,
    publicPath: './',
    outputDir: './dist',

    css: {
        extract: false,
        loaderOptions: {
            css: {
                // The interface loads images at runtime relative to
                // index.html (public/img/...); webpack does not resolve these
                // url()s. Only the font under src/assets/fonts goes through
                // the build.
                url: {
                    filter: (url) => url.includes('assets/fonts/')
                }
            }
        }
    },

    configureWebpack: {
        // The interface is loaded from disk, not over the network. The size
        // warning of webpack (244 KiB) is meant for websites; the bundle is
        // larger because of the embedded icons, and that is fine.
        performance: { hints: false }
    }
}
