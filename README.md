# spy-ast

`spy-ast` is a parser for a subset of Python containing most commonly
used features that can be translated to compiled languages. It
returns nodes that are compatible with Python's built-in `ast`
module when the input stays within the Python-compatible subset.

For dialect features that Python does not support, the tree can
diverge. For example, `spy-ast` supports `match` as an expression
like many compiled languages do; Python's built-in parser only
accepts `match` as a statement.

We will try to stick to the python subset for compatibility reasons
where possible. We want to reuse as much of the existing python
ecosystem and libraries as possible.

The decisions to diverge are not taken lightly. Only when the
overwhelming consensus of compiled languages differs from python's
choices, we introduce equivalent constructs.

Python was designed to be a beginner friendly language. Static python
as defined in this module is mostly aimed at agents.

## Drop-in replacement for `ast`

`spy_ast.ast` mirrors the standard library's `ast` module and can replace
it wherever a parser is needed, e.g. in [py2many](../py2many):

```python
import spy_ast.ast as ast  # drop-in for `import ast`

tree = ast.parse(source)  # same signature as ast.parse
```

Alternatively, `import spy_ast as ast` exposes the same surface.

Behavior of `ast.parse`:

- Parsing is done entirely by the `spy-ast` dialect parser; the standard
  library parser is never consulted.
- Source within the supported subset — the Python-compatible subset plus
  `match` as an expression — produces trees identical to builtin `ast`,
  with source locations filled in.
- Source outside the supported subset raises `SyntaxError` instead of
  producing a degraded tree. Rejecting the long tail of valid Python
  (decorators, annotations, comprehensions, keyword arguments, ...) is
  deliberate: a successful parse always means a faithful tree.

All other helpers (`dump`, `unparse`, `walk`, `NodeVisitor`,
`NodeTransformer`, `fix_missing_locations`, ...) are the standard library
objects, so existing visitors and rewriters work unchanged on the trees
this parser builds.

The lower-level `spy_ast.parse_module` / `spy_ast.parse_expression`
helpers call the dialect (V) parser directly. It accepts the supported
subset — including `from`-imports, `as` aliases, and `True` / `False` /
`None` constants — and fails loudly on anything else.

## Example

Save this as `dump_ast.py`:

```python
from pathlib import Path
import argparse
import ast
import spy_ast


def parse_source(path: Path) -> ast.Module:
    source = path.read_text()
    return spy_ast.parse_module(source)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("path", nargs="?", default="test.py")
    args = parser.parse_args()

    # _ensure_macos_homebrew_lib_path()
    tree = parse_source(Path(args.path))
    print(ast.dump(tree, indent=2))


if __name__ == "__main__":
    main()
```

Create a Python-compatible input file:

```sh
cat > test.py <<'PY'
def score(value):
    if value > 10:
        return value + 1
    return 0


print(score(12))
PY
```

Then parse and dump it:

```sh
python dump_ast.py test.py
```

Because `test.py` uses Python-compatible syntax, its AST shape should
match what you would expect from Python's built-in `ast.parse`.

## Dialect Divergence

`spy-ast` intentionally diverges for syntax outside Python's grammar. For
example, this dialect accepts `match` where an expression is expected:

```python
value = match x:
    1: "one"
    _: "other"
```

That source is not valid Python, so `ast.parse` cannot produce a comparable
built-in AST. In cases like this, `spy-ast` still reuses familiar built-in AST
node shapes where practical, but compatibility with `ast` only applies to the
Python-compatible subset.

Match expressions nest: an arm body may itself be a match, and a match may
be used as another match's subject when parenthesized. A match may also be
wrapped in parentheses, with its arms laid out on following lines:

```python
value = (
    match x:
        1: match y:
            2: "a"
            _: "b"
        _: "c"
)
```

The closing paren may sit at the enclosing indent or at/below the arm
indent. An unparenthesized match used directly as a subject (`match match
x: ... :`) is rejected: closing the inner match requires a dedent, which
cannot land on a fresh indent level. Parenthesize the subject instead.

Matches also work unparenthesized inside brackets (call arguments, list /
set / dict displays, subscripts, conditions), terminating at `,`, `)`,
`]` or `}`:

```python
label = str(match code:
    43: "plus"
    _: "other")
```

Arm bodies are single test-expressions (parenthesize tuple arms); a
trailing comma always ends the match. Closers must not dedent past the
enclosing statement's indent, and no blank line may follow the
terminating comma while still inside brackets.

A `match` in statement position is a match *statement*, desugared to an
if/elif chain. Arms are full suites, so this is the way to write
multi-statement dispatch:

```python
match code:
    43: print("plus")
    _: print("other")
```

Only int-literal patterns and `_` are supported (named captures, arms
after `_`, and wildcard-only matches are rejected); a missing wildcard
falls through like if/elif without else. Non-trivial subjects are
evaluated once via a walrus temporary. Since `match` stays a soft
keyword, non-match uses (`match = 5`, `match(x)`) keep parsing as
before.

### Arrow Lambdas

`spy-ast` also accepts JS-like arrow lambda expressions with optional
parameter type annotations, producing standard `ast.Lambda` nodes (with
`ast.arg.annotation` populated when types are provided):

```python
add = (x: i32, y: i32) -> x + y
inc = x -> x + 1
zero = () -> 0
```

Parenthesized parameter lists support the same parameter forms as `def`
(optional annotations, defaults, `*args`, `**kwargs`, `/`, `*`). A single
untyped parameter may omit parentheses (`x -> x + 1`); typed parameters
must be parenthesized. Arrow lambdas are right-associative
(`(x: i32) -> (y: i32) -> x + y`).
