<?php

namespace App\Providers;

use Illuminate\Pagination\Paginator;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        $shouldForceHttps = $this->app->environment('production')
            || (bool) config('app.force_https', false)
            || str_starts_with((string) config('app.url', ''), 'https://');

        if ($shouldForceHttps) {
            URL::forceScheme('https');

            Paginator::currentPathResolver(function (): string {
                $currentUrl = $this->app['request']->url();

                return preg_replace('/^http:\/\//i', 'https://', $currentUrl) ?? $currentUrl;
            });
        }
    }
}
