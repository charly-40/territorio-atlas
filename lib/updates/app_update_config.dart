class AppUpdateConfig {
  const AppUpdateConfig({
    required this.owner,
    required this.repository,
    required this.branch,
    required this.manifestPath,
  });

  static const production = AppUpdateConfig(
    owner: 'charly-40',
    repository: 'territorio-atlas-releases',
    branch: 'main',
    manifestPath: 'update.json',
  );

  final String owner;
  final String repository;
  final String branch;
  final String manifestPath;

  Uri get manifestUri => Uri.https(
    'raw.githubusercontent.com',
    '/$owner/$repository/$branch/$manifestPath',
  );

  Uri releaseByTagUri(String tag) => Uri.https(
    'api.github.com',
    '/repos/$owner/$repository/releases/tags/$tag',
  );
}
