# PHP security review — November 19, 2026

MiLog's development and production Dockerfiles used PHP 8.5.12. PHP's
November 19 security release for that branch is **8.5.13**. Both Dockerfiles,
the local image tag, and Composer's platform metadata now target 8.5.13.
Locked application dependencies are unchanged. These are PHP runtime fixes;
updating Composer packages alone would not apply them.

## Findings

The table groups the CVEs listed in the PHP 8.5.13 changelog. Applicability
describes the checked-in application and deployment configuration; live VM
configuration and installed image digests have not been inspected.

| CVEs | Area | MiLog assessment |
| --- | --- | --- |
| CVE-2026-129289 | FPM request smuggling | Conditional: requires persistent FastCGI connections and unread input. Neither Nginx configuration enables `fastcgi_keep_conn`; its default is off. Keep backend reuse disabled. |
| CVE-2026-129291 | FPM privilege escalation | Relevant container runtime: official PHP-FPM images enable `catch_workers_output`. Exploitation also requires code execution in a worker. Container isolation does not fix the issue. |
| CVE-2026-129292 | FPM status XSS | No FPM status endpoint is configured in this repository. |
| CVE-2026-115560, CVE-2026-126714, CVE-2026-129481 | Native sessions | Laravel uses its own session layer; production selects Redis. No native `session_start()` or serializer switching was found in application code. Disable native upload progress as defense in depth against session processing before application code. |
| CVE-2026-129474, CVE-2026-129182, CVE-2026-129496 | Core/backtraces/date | Included runtime components; upgrade without assuming application code rules out the required failure conditions. |
| CVE-2026-129501 | DOM | XML extensions are present; update the runtime. |
| CVE-2026-128090 | PHAR | No application PHAR signature verification was found; update the bundled component. |
| CVE-2026-128064, CVE-2026-127960 | Streams | Included stream wrappers; update the runtime. |
| CVE-2026-48841, CVE-2026-129438 | URI | No direct application use of the native URI API was found; update the bundled component. |
| CVE-2026-15353, CVE-2026-129506 | SOAP | Neither Dockerfile installs SOAP; no application SOAP use was found. |
| CVE-2026-129538 | CGI | MiLog serves requests through FPM, not CGI. |

All listed fixes are supplied by PHP 8.5.13. Disabling upload progress is a
supplementary mitigation, not a replacement for rebuilding the runtime.
Normal file uploads remain enabled. The same INI file is installed in both
images under `/usr/local/etc/php/conf.d/zz-milog.ini`; local Compose also mounts
it there for development.

## Validation and release

`ProductionInfrastructureTest::testRuntimeIncludesNovemberSecurityFixes`
checks the executing PHP version and effective upload-progress setting. The
existing image publishing workflow builds the development runtime with
`--pull` and runs the complete PHPUnit suite against PostgreSQL before
publishing production images.

Local static checks verified JSON/YAML parsing, Composer content-hash and
platform consistency, unchanged locked dependencies, Docker configuration
wiring, and whitespace. Runtime tests and image builds could not run in the
editing session: there is no host PHP/Composer installation, and access to
the Docker socket is denied. Docker Hub manifest inspection also failed
because registry DNS resolution is unavailable. The official Docker source
metadata lists 8.5.13, but the published tag could not be independently
confirmed or pulled here. A successful image build and test run remain
release gates.

For local validation on a Docker-enabled host:

```sh
docker compose build --pull milog-phpfpm
docker compose up -d --wait milog-postgres milog-redis milog-phpfpm
docker compose exec -T milog-phpfpm php -v
docker compose exec -T milog-phpfpm vendor/bin/phpunit
```

For production, commit/push the reviewed changes and run **Publish API
images**. Deploy the PHP/Nginx digest pair from that successful run using the
[FullHost deployment guide](production-fullhost-v4.md). After updating both
image references in the VM's protected `docker/production.env`:

```sh
docker compose --env-file docker/production.env -f docker-compose.production.yml pull api nginx
docker compose --env-file docker/production.env -f docker-compose.production.yml up -d --wait api nginx
docker compose --env-file docker/production.env -f docker-compose.production.yml exec -T api php -v
docker compose --env-file docker/production.env -f docker-compose.production.yml exec -T api php -r 'if (version_compare(PHP_VERSION, "8.5.13", "<") || filter_var(ini_get("session.upload_progress.enabled"), FILTER_VALIDATE_BOOLEAN)) { exit(1); } echo "PHP security runtime check passed\n";'
curl -fsS -H 'Host: api.milog.ca' http://127.0.0.1:8080/ready
```

These PHP inspection commands do not need application secrets. No database
migration or signing-key change is required by this patch. Existing running
containers remain on their old runtime until replaced.

Follow-up: Chris reports that the patched images from **Publish API images**
were successfully deployed to production. The deployed digests and live
runtime checks have not been independently verified in this editing session.

## Sources

- [PHP release announcement](https://www.php.net/archive/2026.php)
- [PHP 8.5.13 changelog](https://www.php.net/ChangeLog-8.php#PHP_8_5_13)
- [Official Docker PHP version metadata](https://github.com/docker-library/php/blob/master/versions.json)
- [FPM request smuggling advisory](https://github.com/php/php-src/security/advisories/GHSA-qc49-hpvq-g2w6)
- [FPM privilege escalation advisory](https://github.com/php/php-src/security/advisories/GHSA-jm4m-qfqx-967m)
- [Native session file advisory](https://github.com/php/php-src/security/advisories/GHSA-fm2m-fjf5-v3cp)
