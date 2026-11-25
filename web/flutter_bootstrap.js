{{flutter_js}}
{{flutter_build_config}}

// Mesmo carregamento do bootstrap padrão do Flutter, mais a remoção do
// carregamento em HTML (#splash de index.html) quando o app já desenhou.
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
    // Dois quadros garantem que a primeira tela do Flutter já foi pintada.
    requestAnimationFrame(() =>
      requestAnimationFrame(() => document.getElementById('splash')?.remove()),
    );
  },
});
