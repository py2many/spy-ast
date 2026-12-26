module pyast_test

import pyast

fn test_parse_expression_returns_typed_ast() {
	expr := pyast.parse_expression('match x:
    0: 10
    name: name
    _: 99
')!
	match expr {
		pyast.MatchExpr {
			assert expr.cases.len == 3
			assert expr.cases[0].pattern is pyast.ValuePattern
			assert expr.cases[1].pattern is pyast.BindPattern
			assert expr.cases[2].pattern is pyast.WildcardPattern
		}
		else {
			assert false
		}
	}
}

fn test_parse_module_returns_typed_ast() {
	mod := pyast.parse_module('x = 1
print(x)
')!
	assert mod.body.len == 2
	assert mod.body[0] is pyast.AssignStmt
	assert mod.body[1] is pyast.ExprStmt
}

fn test_parse_arrow_lambda_returns_typed_ast() {
	expr := pyast.parse_expression('(x:i32, y:i32) -> x + y')!
	match expr {
		pyast.LambdaExpr {
			assert expr.args.args.len == 2
			assert expr.args.args[0].name == 'x'
			assert expr.args.args[1].name == 'y'
			assert expr.args.args[0].annotation != none
			assert expr.args.args[1].annotation != none
			assert expr.body is pyast.BinaryExpr
		}
		else {
			assert false
		}
	}
}
