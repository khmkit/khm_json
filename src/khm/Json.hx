package khm;

import haxe.macro.Expr;
import khm.json.JsonReadBuilder;
import khm.json.JsonWriteBuilder;

class Json {
	/**
		Parses a JSON string into a strongly-typed Haxe structure or abstract in a single fast pass.
		Target type `T` is automatically inferred from the expected variable or expression type.
	**/
	public static macro function parse(str:Expr):Expr {
		return JsonReadBuilder.build(str);
	}

	/**
		Serializes a strongly-typed Haxe structure, enum, abstract, collection, or primitive into a JSON string.
	**/
	public static macro function stringify(value:Expr):Expr {
		return JsonWriteBuilder.build(value);
	}
}
