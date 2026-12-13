use strict;
use warnings;
BEGIN {
    use Cwd qw(abs_path getcwd);
    my $root = abs_path(getcwd());
    $ENV{TEST_NGINX_CAPTCHA_ROOT} = $root;
    my $gd_root = $ENV{TEST_NGINX_GD_ROOT} || "$root/../lua-resty-gd";
    $ENV{TEST_NGINX_RESTY_LUALIB} = "$root/lib;$gd_root/lib";
    my $lua_root = $root;
    $lua_root =~ s/\\/\\\\/g;
    $lua_root =~ s/"/\\"/g;
    $gd_root =~ s/\\/\\\\/g;
    $gd_root =~ s/"/\\"/g;
    $ENV{TEST_NGINX_INIT_BY_LUA} =
        qq{package.path = "$lua_root/lib/?.lua;$lua_root/lib/?/init.lua;$gd_root/lib/?.lua;$gd_root/lib/?/init.lua;" .. package.path};
}
use Test::Nginx::Socket::Lua;

repeat_each(1);
plan tests => repeat_each() * blocks() * 2;
no_long_string();
run_tests();

__DATA__

=== TEST 1: generate a configured captcha
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        local root = os.getenv("TEST_NGINX_CAPTCHA_ROOT")
        assert(cap:font(root .. "/examples/Vera.ttf"))
        assert(cap:string("ABC123"))
        assert(cap:bgcolor(61, 174, 233))
        assert(cap:fgcolor(49, 54, 59))
        assert(cap:line(true))
        assert(cap:scribble(5))
        assert(cap:generate())
        local x, y = cap.im:sizeXY()
        assert(x == 240 and y == 45)
        assert(cap:getStr() == "ABC123")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok

=== TEST 2: return PNG and JPEG strings
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:string("PNG"))
        local png, png_err = cap:pngStr()
        assert(png and not png_err and png:sub(1, 8) == "\137PNG\013\010\026\010")
        local jpeg, jpeg_err = cap:jpegStr(70)
        assert(jpeg and not jpeg_err and jpeg:sub(1, 2) == "\255\216" and jpeg:sub(-2) == "\255\217")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok


=== TEST 3: batch character draws and reject out-of-range values
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local calls = 0
        package.loaded["resty.random"] = {
            bytes = function(size, strong)
                assert(strong)
                calls = calls + 1
                if calls == 1 then
                    assert(size == 24)
                    return string.rep(string.char(255), 4) .. string.rep(string.char(0), 20)
                end
                return string.rep(string.char(0), size - 1) .. string.char(1)
            end
        }
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:alphabet("ABC"))
        assert(cap:length(6))
        assert(cap:generate())
        ngx.say(cap:getStr())
    }
}
--- request
GET /t
--- response_body
AAAAAB

=== TEST 4: random source failure never selects predictable characters
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local rng = {}
        package.loaded["resty.random"] = rng
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:alphabet("ABC"))
        assert(cap:length(1))
        local ok, err = cap:generate()
        assert(not ok and err)
        rng.bytes = function() return nil, "random unavailable" end
        ok, err = cap:generate()
        assert(not ok and err == "random unavailable")
        rng.bytes = function() return "abc" end
        ok, err = cap:generate()
        assert(not ok and err)
        rng.bytes = function(size) return string.rep(string.char(255), size) end
        ok, err = cap:generate()
        assert(not ok and err)
        rng.bytes = function() return nil, "random unavailable" end
        assert(cap:string("fixed"))
        assert(cap:generate())
        ngx.say(cap:getStr())
    }
}
--- request
GET /t
--- response_body
fixed
