#!/bin/sh
set -e

cd /var/www/html

echo "[sak-itk] Initializing storage directories..."
mkdir -p \
    storage/app/public/proposals \
    storage/app/public/pendukung \
    storage/app/public/bukti_pengeluaran \
    storage/app/private \
    storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/views \
    storage/logs \
    bootstrap/cache

# Seed bundled sample proposal PDF into persistent volume if missing
if [ -f /var/www/html/docker/sample_proposal_kegiatan.pdf ] && [ ! -f /var/www/html/storage/app/public/proposals/sample_proposal_kegiatan.pdf ]; then
    cp /var/www/html/docker/sample_proposal_kegiatan.pdf /var/www/html/storage/app/public/proposals/sample_proposal_kegiatan.pdf || true
fi

# Ensure public/storage symlink exists
php artisan storage:link --force || true

# Wait for MySQL/database PDO readiness (up to 45 seconds)
if [ "${DB_CONNECTION:-mysql}" != "sqlite" ] && [ -n "${DB_HOST:-}" ]; then
    echo "[sak-itk] Waiting for database ${DB_CONNECTION:-mysql}://${DB_HOST}:${DB_PORT:-3306}/${DB_DATABASE:-}..."
    i=1
    while [ "$i" -le 45 ]; do
        if php -r '
            $driver = getenv("DB_CONNECTION") ?: "mysql";
            $host = getenv("DB_HOST");
            $port = getenv("DB_PORT") ?: ($driver === "pgsql" ? 5432 : 3306);
            $db = getenv("DB_DATABASE") ?: "";
            $user = getenv("DB_USERNAME") ?: "";
            $pass = getenv("DB_PASSWORD") ?: "";
            try {
                $dsn = "{$driver}:host={$host};port={$port};dbname={$db}";
                new PDO($dsn, $user, $pass, [PDO::ATTR_TIMEOUT => 2]);
                exit(0);
            } catch (Throwable $e) {
                exit(1);
            }
        '; then
            echo "[sak-itk] Database connection established."
            break
        fi
        sleep 1
        i=$((i + 1))
    done
fi

# Clear any stale cached files before migrating
php artisan config:clear || true
php artisan route:clear || true
php artisan view:clear || true

# Run migrations idempotently
echo "[sak-itk] Running Laravel database migrations..."
php artisan migrate --force --no-interaction

# Auto-seed initial FSTI ITK data ONLY when users table is empty
if [ "${AUTO_SEED_DEMO:-true}" = "true" ]; then
    USER_COUNT=$(php -r '
        require "vendor/autoload.php";
        $app = require "bootstrap/app.php";
        $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
        try {
            echo Illuminate\Support\Facades\DB::table("users")->count();
        } catch (Throwable $e) {
            echo "0";
        }
    ')
    if [ "${USER_COUNT}" = "0" ]; then
        echo "[sak-itk] Empty database detected — seeding FSTI ITK users, SBM, and initial documents..."
        php artisan db:seed --force --no-interaction
    else
        echo "[sak-itk] Database already has ${USER_COUNT} user(s) — skipping initial seeder."
    fi
fi

# Rebuild production caches
echo "[sak-itk] Optimizing Laravel caches..."
php artisan config:cache
php artisan route:cache
php artisan view:cache

echo "[sak-itk] Startup initialization complete."
