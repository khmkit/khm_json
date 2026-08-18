package khm.json;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

@:noCompletion
class JsonCodecMacro {
	// The generated module cannot name a private typedef from the caller.
	static function visibleType(t:Type):Type {
		return switch t {
			case TType(ref, _) if (ref.get().isPrivate): Context.follow(t);
			case TInst(_, _) | TType(_, _) | TEnum(_, _) | TAbstract(_, _):
				TypeTools.map(t, visibleType);
			default: t;
		};
	}

	public static function build(?method:String):ComplexType {
		final t:Type = switch Context.getLocalType() {
			case TInst(_, [value]): value;
			default: Context.fatalError("Expected a concrete JSON type", Context.currentPos());
		}
		final prefix = method == null ? "Codec" : "Codec_" + method;
		final name = JsonBuilderTools.getGeneratedClassName(prefix, t);
		final path = {pack: ["khm"], name: name};
		try {
			Context.getType("khm." + name);
		} catch (_:Dynamic) {
			final ct = Context.toComplexType(visibleType(t));
			if (ct == null)
				Context.fatalError("Expected a concrete JSON type", Context.currentPos());
			// Only the public signature needs the expanded type. Keep typedef hooks in the builders.
			final parse = method == "stringify" ? null : JsonReadBuilder.build(macro raw, t);
			final write = method == "parse" ? null : JsonWriteBuilder.build(macro value, t);
			final cls = macro class $name {
				public static inline function parse(raw:String):$ct {
					return $parse;
				}

				public static inline function stringify(value:$ct):String {
					return $write;
				}
			};
			cls.pack = path.pack;
			if (method != null) cls.fields = cls.fields.filter(f -> f.name == method);
			Context.defineType(cls);
		}
		return TPath(path);
	}
}
#end
