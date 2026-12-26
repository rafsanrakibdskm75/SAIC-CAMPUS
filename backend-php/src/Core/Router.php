<?php
declare(strict_types=1);

namespace SaicCampus\Core;

final class Router
{
    /** @var array<int, array{method:string,pattern:string,regex:string,paramNames:array<int,string>,handlers:array<int,callable>}> */
    private array $routes = [];

    /** @param array<int, string>|string $paths */
    public function add(string $method, string|array $paths, callable ...$handlers): void
    {
        $method = strtoupper($method);
        $pathList = is_array($paths) ? $paths : [$paths];

        foreach ($pathList as $pattern) {
            $norm = $pattern === '/' ? '/' : rtrim($pattern, '/');
            [$regex, $paramNames] = $this->compilePattern($norm);
            $this->routes[] = [
                'method' => $method,
                'pattern' => $norm,
                'regex' => $regex,
                'paramNames' => $paramNames,
                'handlers' => $handlers,
            ];
        }
    }

    /** @param array<int, string>|string $paths */
    public function get(string|array $paths, callable ...$handlers): void
    {
        $this->add('GET', $paths, ...$handlers);
    }

    /** @param array<int, string>|string $paths */
    public function post(string|array $paths, callable ...$handlers): void
    {
        $this->add('POST', $paths, ...$handlers);
    }

    /** @param array<int, string>|string $paths */
    public function put(string|array $paths, callable ...$handlers): void
    {
        $this->add('PUT', $paths, ...$handlers);
    }

    /** @param array<int, string>|string $paths */
    public function patch(string|array $paths, callable ...$handlers): void
    {
        $this->add('PATCH', $paths, ...$handlers);
    }

    /** @param array<int, string>|string $paths */
    public function delete(string|array $paths, callable ...$handlers): void
    {
        $this->add('DELETE', $paths, ...$handlers);
    }

    /**
     * @return array{0:string,1:array<int,string>}
     */
    private function compilePattern(string $pattern): array
    {
        $paramNames = [];
        $regex = '';
        $offset = 0;
        if (preg_match_all('#:([a-zA-Z_][a-zA-Z0-9_]*)|\*#', $pattern, $matches, PREG_OFFSET_CAPTURE) > 0) {
            foreach ($matches[0] as $i => [$token, $pos]) {
                $regex .= preg_quote(substr($pattern, $offset, $pos - $offset), '#');
                if ($token === '*') {
                    $regex .= '.*';
                } else {
                    $paramNames[] = $matches[1][$i][0];
                    $regex .= '([^/]+)';
                }
                $offset = $pos + strlen($token);
            }
        }
        $regex .= preg_quote(substr($pattern, $offset), '#');
        return ['#^' . $regex . '$#', $paramNames];
    }

    public function dispatch(Request $req): bool
    {
        $method = $req->method === 'HEAD' ? 'GET' : $req->method;

        foreach ($this->routes as $route) {
            if ($route['method'] !== $method && $route['method'] !== 'ANY') {
                continue;
            }
            if (preg_match($route['regex'], $req->path, $matches)) {
                $params = [];
                foreach ($route['paramNames'] as $i => $name) {
                    $params[$name] = urldecode((string) ($matches[$i + 1] ?? ''));
                }
                $req->params = $params;

                foreach ($route['handlers'] as $handler) {
                    $handler($req);
                }
                return true;
            }
        }

        return false;
    }
}
