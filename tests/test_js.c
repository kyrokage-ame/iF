#include "illca.h"
#include <stdio.h>
#include <string.h>
#include <math.h>

static int checks = 0;
static int failures = 0;
static IllcaJsRuntime *rt = NULL;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } \
} while (0)

static int eval_ok(const char *src, IllcaJsValue *out) {
    char err[512] = "";
    int r = if_js_eval(rt, src, out, err, sizeof(err));
    if (r != IF_OK) printf("eval failed: %s -> %s\n", src, err);
    return r;
}
static double eval_num(const char *src) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return NAN;
    if (out.type != IF_JS_NUMBER) { printf("not number: %s type=%d\n", src, (int)out.type); return NAN; }
    return out.number;
}
static bool eval_bool(const char *src) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return false;
    return out.type == IF_JS_BOOL && out.boolean;
}
static bool eval_str_eq(const char *src, const char *expected) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return false;
    IllcaBuf b;
    if_buf_init(&b);
    if_js_value_to_string(rt, &out, &b);
    bool ok = strcmp(if_buf_cstr(&b), expected) == 0;
    if (!ok) printf("str mismatch: %s -> '%s' expected '%s'\n", src, if_buf_cstr(&b), expected);
    if_buf_free(&b);
    return ok;
}
static int host_add(IllcaJsRuntime *runtime, IllcaJsValue *this_val, IllcaJsValue *args, size_t argc, IllcaJsValue *out, void *ud) {
    (void)runtime; (void)this_val; (void)ud;
    double sum = 0;
    for (size_t i = 0; i < argc; i++) sum += args[i].number;
    *out = if_js_make_number(sum);
    return IF_OK;
}
static char console_lines[4096];
static void on_console(const char *line, void *ud) {
    (void)ud;
    strncat(console_lines, line, sizeof(console_lines) - strlen(console_lines) - 2);
    strncat(console_lines, "\n", sizeof(console_lines) - strlen(console_lines) - 1);
}

int main(void) {
    rt = if_js_new();
    CHECK(rt != NULL);
    if_js_set_console(rt, on_console, NULL);
    IllcaJsValue dummy;

    CHECK(eval_num("1 + 2 * 3") == 7);
    CHECK(eval_num("(1 + 2) * 3") == 9);
    CHECK(eval_num("0x10 + 0b101 + 1e2") == 121);
    CHECK(eval_num("2 ** 10") == 1024);
    CHECK(eval_num("17 % 5") == 2);
    CHECK(eval_num("7 / 2") == 3.5);
    CHECK(eval_str_eq("'a' + 1 + 'b'", "a1b"));
    CHECK(eval_num("'5' - 2") == 3);
    CHECK(eval_num("'5' * '2'") == 10);
    CHECK(eval_bool("1 == '1'"));
    CHECK(eval_bool("1 !== '1'"));
    CHECK(eval_bool("null == undefined"));
    CHECK(eval_bool("null !== undefined"));
    CHECK(eval_bool("3 >= 3 && 2 < 3 || false"));
    CHECK(eval_bool("!0 && !'' && !null"));
    CHECK(eval_num("true ? 10 : 20") == 10);
    CHECK(eval_num("null ?? 42") == 42);
    CHECK(eval_num("0 ?? 42") == 0);
    CHECK(eval_num("0 || 42") == 42);
    CHECK(eval_str_eq("typeof 1", "number"));
    CHECK(eval_str_eq("typeof 'x'", "string"));
    CHECK(eval_str_eq("typeof undefined", "undefined"));
    CHECK(eval_str_eq("typeof notDefinedVar", "undefined"));
    CHECK(eval_str_eq("typeof function(){}", "function"));

    CHECK(eval_num("var a = 5; a += 3; a *= 2; a") == 16);
    CHECK(eval_num("let i = 0; i++; ++i; i-- ; i") == 1);
    CHECK(eval_num("let x = 10; x /= 4; x") == 2.5);
    CHECK(eval_num("const c = 3; c * c") == 9);
    CHECK(eval_num("let s = 0; for (let i = 1; i <= 10; i++) s += i; s") == 55);
    CHECK(eval_num("let s = 0; let i = 0; while (i < 5) { s += i; i++; } s") == 10);
    CHECK(eval_num("let s = 0; let i = 0; do { s += i; i++; } while (i < 4); s") == 6);
    CHECK(eval_num("let s = 0; for (let i = 0; i < 10; i++) { if (i === 3) continue; if (i === 6) break; s += i; } s") == 12);
    CHECK(eval_num("let r = ''; switch (2) { case 1: r = 'one'; break; case 2: r = 'two'; break; default: r = 'other'; } r === 'two' ? 1 : 0") == 1);
    CHECK(eval_num("let s = 0; for (const v of [1,2,3,4]) s += v; s") == 10);
    CHECK(eval_str_eq("let r = ''; for (const ch of 'abc') r += ch + '.'; r", "a.b.c."));
    CHECK(eval_num("if (1 > 2) 10; else if (2 > 1) 20; else 30") == 20);

    CHECK(eval_num("function fib(n) { return n < 2 ? n : fib(n-1) + fib(n-2); } fib(15)") == 610);
    CHECK(eval_num("function makeCounter() { let n = 0; return function() { return ++n; }; } const c1 = makeCounter(); c1(); c1(); c1()") == 3);
    CHECK(eval_num("const add = (a, b) => a + b; add(20, 22)") == 42);
    CHECK(eval_num("const sq = x => x * x; sq(9)") == 81);
    CHECK(eval_num("function sum() { let s = 0; for (let i = 0; i < arguments.length; i++) s += arguments[i]; return s; } sum(1,2,3,4)") == 10);
    CHECK(eval_num("function greet(name = 'world') { return 'hi ' + name; } greet().length") == 8);
    CHECK(eval_num("function rest(first, ...others) { return others.length + first; } rest(10, 1, 2, 3)") == 13);
    CHECK(eval_num("let x = 1; { let x = 2; } x") == 1);
    CHECK(eval_num("var y = 1; { var y = 2; } y") == 2);
    CHECK(eval_num("const obj = { v: 7, getV: function() { return this.v; } }; obj.getV()") == 7);
    CHECK(eval_num("const obj = { v: 7, m() { return this.v * 2; } }; obj.m()") == 14);

    CHECK(eval_num("[1,2,3].length") == 3);
    CHECK(eval_num("const a = [3,1,2]; a.push(4); a.length") == 4);
    CHECK(eval_num("const a = [3,1,2]; a.pop()") == 2);
    CHECK(eval_str_eq("[1,2,3].join('-')", "1-2-3"));
    CHECK(eval_num("[10,20,30].indexOf(20)") == 1);
    CHECK(eval_bool("[10,20,30].includes(30)"));
    CHECK(eval_str_eq("[1,2,3,4].slice(1,3).join(',')", "2,3"));
    CHECK(eval_str_eq("[1,2,3].map(x => x * 2).join(',')", "2,4,6"));
    CHECK(eval_str_eq("[1,2,3,4,5].filter(x => x % 2 === 0).join(',')", "2,4"));
    CHECK(eval_num("let s = 0; [1,2,3].forEach(x => { s += x; }); s") == 6);
    CHECK(eval_num("[1,2,3,4].reduce((acc, x) => acc + x, 0)") == 10);
    CHECK(eval_num("[5,12,8].find(x => x > 10)") == 12);
    CHECK(eval_str_eq("[3,1,2].sort((a,b) => a-b).join(',')", "1,2,3"));
    CHECK(eval_str_eq("[...[1,2], 3].join(',')", "1,2,3"));
    CHECK(eval_num("const [first, second] = [10, 20]; first + second") == 30);
    CHECK(eval_bool("Array.isArray([]) && !Array.isArray({})"));

    CHECK(eval_num("'hello'.length") == 5);
    CHECK(eval_str_eq("'hello'.charAt(1)", "e"));
    CHECK(eval_num("'hello world'.indexOf('world')") == 6);
    CHECK(eval_bool("'hello'.includes('ell')"));
    CHECK(eval_str_eq("'hello world'.slice(6)", "world"));
    CHECK(eval_str_eq("'a,b,c'.split(',').join('|')", "a|b|c"));
    CHECK(eval_str_eq("'Hello'.toUpperCase()", "HELLO"));
    CHECK(eval_str_eq("'Hello'.toLowerCase()", "hello"));
    CHECK(eval_str_eq("'  hi  '.trim()", "hi"));
    CHECK(eval_str_eq("'foo bar foo'.replace('foo', 'baz')", "baz bar foo"));
    CHECK(eval_str_eq("'foo bar foo'.replaceAll('foo', 'baz')", "baz bar baz"));
    CHECK(eval_bool("'hello'.startsWith('he') && 'hello'.endsWith('lo')"));
    CHECK(eval_str_eq("'ab'.repeat(3)", "ababab"));
    CHECK(eval_str_eq("const name = 'Illca'; `hello ${name} ${1+2}`", "hello Illca 3"));
    CHECK(eval_str_eq("`a${`b${2}c`}d`", "ab2cd"));

    CHECK(eval_num("const o = {a: 1, b: 2}; o.a + o['b']") == 3);
    CHECK(eval_str_eq("Object.keys({a:1,b:2}).join(',')", "a,b"));
    CHECK(eval_num("Object.values({a:1,b:2}).reduce((x,y)=>x+y,0)") == 3);
    CHECK(eval_num("const t = Object.assign({}, {a:1}, {b:2}); t.a + t.b") == 3);
    CHECK(eval_num("const {a, b: renamed} = {a: 5, b: 6}; a + renamed") == 11);
    CHECK(eval_num("const base = {x: 1}; const ext = {...base, y: 2}; ext.x + ext.y") == 3);
    CHECK(eval_bool("'a' in {a: 1}"));

    CHECK(eval_num("function Animal(name) { this.name = name; } Animal.prototype.speak = function() { return this.name + ' speaks'; }; const a = new Animal('cat'); a.speak() === 'cat speaks' ? 1 : 0") == 1);
    CHECK(eval_bool("function Foo() {} const f = new Foo(); f instanceof Foo"));
    CHECK(eval_num("class Point { constructor(x, y) { this.x = x; this.y = y; } sum() { return this.x + this.y; } } new Point(3, 4).sum()") == 7);
    CHECK(eval_num("class Counter { constructor() { this.n = 0; } inc() { return ++this.n; } } const c = new Counter(); c.inc(); c.inc()") == 2);

    CHECK(eval_num("Math.floor(3.7) + Math.ceil(3.2) + Math.round(3.5)") == 11);
    CHECK(eval_num("Math.max(1, 9, 3) + Math.min(1, 9, 3)") == 10);
    CHECK(eval_num("Math.pow(2, 8) + Math.sqrt(16) + Math.abs(-5)") == 265);
    CHECK(eval_bool("Math.PI > 3.14 && Math.PI < 3.15 && Math.E > 2.71"));
    CHECK(eval_bool("Math.random() >= 0 && Math.random() < 1"));
    CHECK(eval_str_eq("JSON.stringify({a: 1, b: [2, 3]})", "{\"a\":1,\"b\":[2,3]}"));
    CHECK(eval_num("JSON.parse('{\"a\": 41}').a + 1") == 42);
    CHECK(eval_str_eq("JSON.parse('[1,\"x\",true,null]')[1]", "x"));
    CHECK(eval_num("Number('42') + parseInt('17px') + parseFloat('0.5')") == 59.5);
    CHECK(eval_str_eq("String(123) + Boolean(1)", "123true"));
    CHECK(eval_bool("isNaN(NaN) && isNaN('abc') && !isNaN(5)"));

    CHECK(eval_str_eq("try { throw new Error('boom'); } catch (e) { e.message }", "boom"));
    CHECK(eval_num("let r = 0; try { r = 1; } catch (e) { r = 2; } finally { r += 10; } r") == 11);
    CHECK(eval_str_eq("try { null.x; } catch (e) { e.name }", "TypeError"));
    CHECK(eval_str_eq("try { notDefinedVar; } catch (e) { e.name }", "ReferenceError"));
    CHECK(eval_num("function mayThrow(x) { if (x < 0) throw 'negative'; return x; } try { mayThrow(-1); } catch (e) { e === 'negative' ? 99 : 0 }") == 99);

    CHECK(eval_bool("/^\\d+$/.test('12345')"));
    CHECK(eval_bool("!/^\\d+$/.test('12a')"));
    CHECK(eval_str_eq("'a1b2c3'.replace(/\\d/g, '#')", "a#b#c#"));
    CHECK(eval_num("const m = new Map(); m.set('a', 1); m.set('b', 2); m.get('a') + m.size") == 3);
    CHECK(eval_num("const s = new Set([1,2,2,3]); s.size") == 3);
    eval_ok("let p = 0; Promise.resolve(41).then(v => { p = v + 1; });", &dummy);
    CHECK(eval_num("p") == 42);
    eval_ok("let t = 0; setTimeout(() => { t = 7; }, 0);", &dummy);
    CHECK(eval_num("t") == 7);

    CHECK(eval_str_eq("let fns = []; for (let i = 0; i < 3; i++) fns.push(() => i); fns.map(f => f()).join(',')", "0,1,2"));
    CHECK(eval_num("class Animal2 { constructor(name) { this.name = name; } speak() { return this.name; } } class Dog extends Animal2 { constructor() { super('dog'); } speak() { return super.speak() + '!'; } } new Dog().speak() === 'dog!' ? 1 : 0") == 1);
    CHECK(eval_num("'\u3042\u3044\u3046'.length") == 3);
    CHECK(eval_bool("/^(a+)(b*)$/.test('aabbb')"));
    CHECK(eval_num("const mm = new Map([['a', 1]]); mm.get('a')") == 1);
    eval_ok("console.log('hello', 42)", &(IllcaJsValue){0});
    CHECK(strstr(console_lines, "hello 42") != NULL);
    CHECK(strstr(if_js_console_output(rt), "hello 42") != NULL);
    CHECK(if_js_arena_bytes(rt) > 0);

    IllcaJsValue host_fn = if_js_make_native(rt, "hostAdd", host_add, NULL);
    CHECK(if_js_define_global(rt, "hostAdd", host_fn) == IF_OK);
    CHECK(eval_num("hostAdd(1, 2, 3)") == 6);
    IllcaJsValue host_obj = if_js_make_object(rt);
    CHECK(if_js_object_set(rt, &host_obj, "value", if_js_make_number(123)) == IF_OK);
    IllcaJsValue got;
    CHECK(if_js_object_get(rt, &host_obj, "value", &got) == IF_OK && got.number == 123);
    CHECK(if_js_define_global(rt, "hostObj", host_obj) == IF_OK);
    CHECK(eval_num("hostObj.value + 1") == 124);
    IllcaJsValue fn_val;
    CHECK(eval_ok("(function(x) { return x * 3; })", &fn_val) == IF_OK);
    IllcaJsValue call_arg = if_js_make_number(14);
    IllcaJsValue call_out;
    char err[512] = "";
    CHECK(if_js_call(rt, &fn_val, NULL, &call_arg, 1, &call_out, err, sizeof(err)) == IF_OK && call_out.number == 42);
    IllcaJsValue str_val = if_js_make_string(rt, "host string");
    CHECK(str_val.type == IF_JS_STRING && strcmp(str_val.string, "host string") == 0);
    CHECK(if_js_make_bool(true).boolean == true);
    CHECK(if_js_make_null().type == IF_JS_NULL);
    CHECK(if_js_make_undefined().type == IF_JS_UNDEFINED);

    char syntax_err[512] = "";
    int syntax_result = if_js_eval(rt, "let = ;", &dummy, syntax_err, sizeof(syntax_err));
    CHECK(syntax_result == IF_ERR_PARSE);
    CHECK(syntax_err[0] != 0);
    char runtime_err[512] = "";
    int runtime_result = if_js_eval(rt, "throw new Error('runtime boom')", &dummy, runtime_err, sizeof(runtime_err));
    CHECK(runtime_result != IF_OK);
    CHECK(strstr(runtime_err, "runtime boom") != NULL);

    IllcaDocument *doc = if_document_new();
    CHECK(doc != NULL);
    const char *html = "<html><head><title>Old Title</title></head><body>"
        "<h1 id=\"title\" class=\"head main\">Hello</h1>"
        "<p class=\"msg\">first</p><p class=\"msg\">second</p>"
        "<button id=\"btn\">Click</button><div id=\"box\"></div>"
        "</body></html>";
    CHECK(if_html_parse(doc, html, strlen(html)) == IF_OK);
    if_js_set_document(rt, doc);
    CHECK(eval_str_eq("document.title", "Old Title"));
    CHECK(eval_str_eq("document.querySelector('#title').textContent", "Hello"));
    CHECK(eval_str_eq("document.getElementById('title').tagName", "H1"));
    CHECK(eval_num("document.querySelectorAll('.msg').length") == 2);
    CHECK(eval_str_eq("document.querySelectorAll('.msg')[1].textContent", "second"));
    CHECK(eval_bool("document.body !== null && document.head !== null"));
    eval_ok("document.querySelector('#title').textContent = 'Changed'", &dummy);
    IllcaNode *title_node = if_dom_query_selector(doc->root, "#title");
    CHECK(title_node != NULL);
    IllcaBuf text_buf;
    if_buf_init(&text_buf);
    if_dom_text_content(title_node, &text_buf);
    CHECK(strcmp(if_buf_cstr(&text_buf), "Changed") == 0);
    if_buf_free(&text_buf);
    eval_ok("const el = document.createElement('span'); el.textContent = 'created'; el.setAttribute('data-x', '9'); document.body.appendChild(el);", &dummy);
    CHECK(eval_str_eq("document.querySelector('span').textContent", "created"));
    CHECK(eval_str_eq("document.querySelector('span').getAttribute('data-x')", "9"));
    eval_ok("document.getElementById('box').innerHTML = '<b>bold</b> text'", &dummy);
    CHECK(eval_str_eq("document.querySelector('#box b').textContent", "bold"));
    CHECK(eval_bool("document.querySelector('#box').innerHTML.includes('<b>')"));
    eval_ok("const t = document.getElementById('title'); t.style.color = 'red'; t.style.fontSize = '20px';", &dummy);
    const char *style_attr = if_dom_get_attr(title_node, "style");
    CHECK(style_attr != NULL && strstr(style_attr, "color: red") != NULL);
    CHECK(style_attr != NULL && strstr(style_attr, "font-size: 20px") != NULL);
    CHECK(eval_str_eq("document.getElementById('title').style.color", "red"));
    CHECK(eval_bool("document.getElementById('title').classList.contains('main')"));
    eval_ok("document.getElementById('title').classList.add('extra')", &dummy);
    CHECK(if_dom_has_class(title_node, "extra"));
    eval_ok("document.getElementById('title').classList.remove('extra')", &dummy);
    CHECK(!if_dom_has_class(title_node, "extra"));
    CHECK(eval_bool("document.getElementById('title').classList.toggle('toggled')"));
    CHECK(if_dom_has_class(title_node, "toggled"));
    eval_ok("let clicks = 0; document.getElementById('btn').addEventListener('click', function(event) { clicks++; event.preventDefault(); this.textContent = 'Clicked ' + clicks; });", &dummy);
    IllcaNode *btn = if_dom_get_element_by_id(doc, "btn");
    CHECK(btn != NULL);
    bool not_prevented = if_js_dispatch_click(rt, btn);
    CHECK(not_prevented == false);
    CHECK(eval_num("clicks") == 1);
    CHECK(eval_str_eq("document.getElementById('btn').textContent", "Clicked 1"));
    eval_ok("document.getElementById('btn').click()", &dummy);
    CHECK(eval_num("clicks") == 2);
    eval_ok("const parent = document.getElementById('box'); const child = document.querySelector('#box b'); parent.removeChild(child);", &dummy);
    CHECK(eval_bool("document.querySelector('#box b') === null"));
    eval_ok("document.title = 'New Title'", &dummy);
    CHECK(eval_str_eq("document.title", "New Title"));

    char limit_err[512] = "";
    int limit_result = if_js_eval(rt, "while (true) {}", &dummy, limit_err, sizeof(limit_err));
    CHECK(limit_result != IF_OK);
    CHECK(strstr(limit_err, "instruction limit") != NULL);

    if_document_destroy(doc);
    if_js_destroy(rt);
    printf("test_js: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
