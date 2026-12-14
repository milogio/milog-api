import { fileURLToPath } from 'node:url';
import { build, context } from 'esbuild';
import { compile } from 'sass';

const options = {
    entryPoints: {
        'js/app': 'resources/js/app.js',
        'css/app': 'resources/sass/app.scss',
    },
    outdir: 'public',
    bundle: true,
    minify: process.argv.includes('--production'),
    plugins: [{
        name: 'sass',
        setup(build) {
            build.onLoad({ filter: /\.scss$/ }, ({ path }) => {
                const { css, loadedUrls } = compile(path, {
                    loadPaths: ['node_modules'],
                    quietDeps: true,
                });

                return {
                    contents: css,
                    loader: 'css',
                    watchFiles: loadedUrls.map(fileURLToPath),
                };
            });
        },
    }],
};

if (process.argv.includes('--watch')) {
    const watcher = await context(options);
    await watcher.watch();
} else {
    await build(options);
}
