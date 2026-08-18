package tests.types;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

class CompileCheck {
	public static macro function error(expr:Expr):Expr {
		try {
			Context.typeof(expr);
		} catch (e:Error) {
			return macro $v{e.message};
		}
		return macro "";
	}
}
