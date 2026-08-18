package khm.json;

#if macro
import haxe.crypto.Md5;
import haxe.format.JsonPrinter;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;

@:noCompletion
class JsonBuilderTools {
	public static function makeSafePath(module:String, name:String, params:Array<Type>):ComplexType {
		final pack = module.split(".");
		final modName = pack.pop();
		final tpParams = params.length > 0 ? [
			for (p in params) TPType(toSafeComplexType(p))
		] : null;
		return TPath({
			pack: pack,
			name: modName,
			sub: modName != name ? name : null,
			params: tpParams
		});
	}

	public static function toSafeTypePath(b:BaseType, params:Array<Type>):ComplexType {
		return if (b.isPrivate) macro :Dynamic else makeSafePath(b.module, b.name, params);
	}

	// Expanding a recursive typedef would leave a private name in the generated signature.
	static function containsPrivateType(t:Type):Bool {
		switch t {
			case TType(_.get().isPrivate => true, _) | TInst(_.get().isPrivate => true, _) |
				TAbstract(_.get().isPrivate => true, _) | TEnum(_.get().isPrivate => true, _):
				return true;
			case TDynamic(null):
				return false;
			default:
		}
		var found = false;
		TypeTools.iter(t, child -> found = found || containsPrivateType(child));
		return found;
	}

	public static function toSafeComplexType(t:Type):ComplexType {
		return try {
			switch t {
				case TEnum(e, params):
					toSafeTypePath(e.get(), params);
				case TAbstract(a, params):
					toSafeTypePath(a.get(), params);
				case TType(tdef, params):
					final def = tdef.get();
					if (!def.isPrivate) return makeSafePath(def.module, def.name, params);
					final base = Context.follow(t);
					containsPrivateType(base) ? macro :Dynamic : Context.toComplexType(base);
				case TInst(c, params):
					final r = c.get();
					switch r.kind {
						case KTypeParameter(_): macro :Dynamic;
						default: toSafeTypePath(r, params);
					}
				case TAnonymous(a):
					TAnonymous([
						for (f in a.get().fields) {
							name: f.name,
							pos: f.pos,
							meta: f.meta.get(),
							access: f.isFinal ? [AFinal] : null,
							kind: FVar(toSafeComplexType(f.type))
						}
					]);
				case TMono(m):
					if (m.get() != null) toSafeComplexType(m.get()) else macro :Dynamic;
				case TLazy(f):
					toSafeComplexType(f());
				case TFun(args, ret):
					TFunction([for (a in args) toSafeComplexType(a.t)], toSafeComplexType(ret));
				default:
					macro :Dynamic;
			}
		} catch (e:Dynamic) {
			macro :Dynamic;
		}
	}

	// Follow plain aliases one at a time. Context.follow would skip a conversion
	// declared by an intermediate typedef. Keep the name of the defining record.
	// Primitive collection fast paths omit the direction and must respect both hooks.
	public static function followAliases(t:Type, ?writing:Bool):Type {
		while (true) {
			switch t {
				case TLazy(resolve):
					t = resolve();
				case TType(ref, params):
					final def = ref.get();
					if (def.type.match(TAnonymous(_))) return t;
					if (writing != false && def.meta.has(":jsonStringify")) return t;
					if (writing != true && (def.meta.has(":jsonParse") || def.meta.has(":json")))
						return t;
					t = TypeTools.applyTypeParameters(def.type, def.params, params);
				default:
					return t;
			}
		}
	}

	public static function getNullParam(t:Type):Null<Type> {
		var cur = t;
		while (true) {
			switch cur {
				case TLazy(resolve):
					cur = resolve();
				case TAbstract(a, [param]):
					final def = a.get();
					return def.name == "Null" && def.module == "StdTypes" ? param : null;
				case TType(tdef, params):
					final def = tdef.get();
					cur = TypeTools.applyTypeParameters(def.type, def.params, params);
				default:
					return null;
			}
		}
	}

	public static function isNullable(t:Type):Bool {
		return getNullParam(t) != null;
	}

	public static function getOptionParam(t:Type):Null<Type> {
		return switch Context.follow(t) {
			case TEnum(e, [elem]) if (e.get().module == "haxe.ds.Option"): elem;
			default: null;
		};
	}

	public static function getPrimitiveKind(t:Type):Null<String> {
		t = followAliases(t);
		if (t.match(TType(_, _)) || isNullable(t)) return null;
		return switch Context.follow(t) {
			case TAbstract(a, _):
				final def = a.get();
				switch def.name {
					case "Int", "Float", "Bool" if (def.module == "StdTypes"): def.name;
					default: null;
				}
			case TInst(c, _) if (c.get().module == "String"):
				"String";
			default: null;
		};
	}

	// Scalar enum abstracts use their underlying JSON value unless validation is required.
	public static function scalarEnumBase(t:Type):Null<Type> {
		return switch Context.follow(t) {
			case TAbstract(a, _) if (a.get().meta.has(":enum")):
				final base = a.get().type;
				getPrimitiveKind(base) == null ? null : base;
			default: null;
		};
	}

	// A root that needs just one built-in operation does not need a generated class.
	public static function builtinRoot(t:Type, allowMaps:Bool):Null<String> {
		if (isNullable(t)) return null;
		function collection(prefix:String, elem:Type):Null<String> {
			final kind = getPrimitiveKind(elem);
			return kind == null ? null : prefix + kind;
		}
		return switch Context.follow(t) {
			case TInst(c, params):
				switch c.get().module {
					case "String": "String";
					case "Date": "Date";
					case "haxe.io.Bytes": "Bytes";
					case "Array": collection("Array", params[0]);
					case "haxe.ds.Vector": collection("Vector", params[0]);
					case "haxe.ds.IntMap" if (allowMaps): collection("IntMap", params[0]);
					case "haxe.ds.StringMap" if (allowMaps): collection("StringMap", params[0]);
					default: null;
				}
			case TAbstract(a, params):
				final def = a.get();
				switch def.module {
					case "StdTypes"
						if (def.name == "Int" || def.name == "Float" || def.name == "Bool"): def.name;
					case "UInt", "haxe.UInt32": "UInt";
					case "Any": "Dynamic";
					case "haxe.ds.Vector": collection("Vector", params[0]);
					case "haxe.ds.Map" if (allowMaps):
						switch getPrimitiveKind(params[0]) {
							case "String": collection("StringMap", params[1]);
							case "Int": collection("IntMap", params[1]);
							default: null;
						}
					default: null;
				}
			case TDynamic(_): "Dynamic";
			default: null;
		};
	}

	public static function isFieldOptional(f:ClassField):Bool {
		return f.meta.has(":optional") || f.meta.has(":default") || isNullable(f.type);
	}

	public static function getJsonKey(meta:MetaAccess, defaultName:String):String {
		if (meta.has(":json")) {
			final entry = meta.extract(":json")[0];
			if (entry.params != null && entry.params.length > 0) {
				switch entry.params[0].expr {
					case EConst(CString(s)):
						return s;
					default:
				}
			}
		}
		return defaultName;
	}

	public static function extractObjectJsonTag(meta:MetaAccess):Null<Map<String, String>> {
		if (!meta.has(":json")) return null;
		for (entry in meta.extract(":json")) {
			if (entry.params != null && entry.params.length > 0) {
				switch entry.params[0].expr {
					case EObjectDecl(fields):
						final map:Map<String, String> = [];
						for (f in fields) {
							switch f.expr.expr {
								case EConst(CString(s)):
									map.set(f.field, JsonPrinter.print(s));
								case EConst(CInt(i)):
									map.set(f.field, Std.string(Std.parseInt(i)));
								case EConst(CFloat(fl)):
									map.set(f.field, Std.string(Std.parseFloat(fl)));
								case EConst(CIdent("true")):
									map.set(f.field, "true");
								case EConst(CIdent("false")):
									map.set(f.field, "false");
								case EConst(CIdent("null")):
									map.set(f.field, "null");
								case EConst(CIdent("_")):
									map.set(f.field, null);
								default:
									map.set(f.field, ExprTools.toString(f.expr));
							}
						}
						return map;
					default:
				}
			}
		}
		return null;
	}

	// One JSON key must have the same role in every constructor. A presence
	// marker tests a field and may share its key with the field itself.
	public static function enumTags(e:EnumType, params:Array<Type>, writing = false):Map<String,
		Map<String, String>> {
		final common = extractObjectJsonTag(e.meta);
		final result = new Map<String, Map<String, String>>();
		final roles = new Map<String, String>();
		function register(key:String, role:String, pos:Position) {
			final prev = roles.get(key);
			if (prev != null && (prev != role || role == "wrapper")) {
				final conflict = prev == role ? "duplicate wrapper" : '$prev and $role';
				Context.error('Conflicting JSON key "$key" in ${e.name} ($conflict)', pos);
			}
			roles.set(key, role);
		}

		for (name in e.names) {
			final ctor = e.constructs.get(name);
			final own = extractObjectJsonTag(ctor.meta);
			if (own == null && common == null) {
				register(getJsonKey(ctor.meta, name), "wrapper", ctor.pos);
				continue;
			}
			final tags = own ?? new Map<String, String>();
			if (common != null) {
				for (key => value in common) if (!tags.exists(key)) tags.set(key, value);
			}
			result.set(name, tags);
			final markers = [];
			for (key => value in tags) {
				if (value == null) markers.push(key);
				else register(key, "tag", ctor.pos);
			}

			switch TypeTools.applyTypeParameters(ctor.type, e.params, params) {
				case TFun([{t: Context.follow(_) => TAnonymous(record)}], _):
					final seen = new Map<String, Bool>();
					for (field in record.get().fields) {
						final key = getJsonKey(field.meta, field.name);
						if (seen.exists(key))
							Context.error('Duplicate JSON key "$key" in $name', field.pos);
						seen.set(key, true);
						final option = getOptionParam(field.type) != null;
						final marker = markers.remove(key);
						if (marker && option)
							Context.error('Option field "$key" cannot be a required presence marker', field.pos);
						// Inline Option fields omit None. Constructor arguments use the enum encoding.
						register(key, option ? "inline Option" : "field", field.pos);
					}
				case TFun(args, _):
					for (arg in args) {
						markers.remove(arg.name);
						register(arg.name, "field", ctor.pos);
					}
				default:
			}

			// Only the key carries meaning when the constructor has no field for the marker.
			for (key in markers) {
				register(key, "marker", ctor.pos);
				if (writing) tags.set(key, "true");
			}
		}
		return result;
	}

	public static function isPresenceMarker(tags:Null<Map<String,
		String>>, key:String):Bool {
		return tags != null && tags.exists(key) && tags.get(key) == null;
	}

	public static function keyPrefix(name:String):String {
		return JsonPrinter.print(name) + ":";
	}

	public static function formatTagPrefix(tags:Null<Map<String,
		String>>, closed:Bool = false):{
		prefix:String,
		count:Int
	} {
		if (tags == null) return {prefix: closed ? "{}" : "{", count: 0};
		final tagPairs:Array<String> = [];
		for (k => v in tags) {
			if (v != null) {
				tagPairs.push(keyPrefix(k) + v);
			}
		}
		if (tagPairs.length == 0) return {prefix: closed ? "{}" : "{", count: 0};
		return {
			prefix: "{" + tagPairs.join(",") + (closed ? "}" : ""),
			count: tagPairs.length
		};
	}

	public static function formatTagObject(tags:Null<Map<String, String>>):String {
		return formatTagPrefix(tags, true).prefix;
	}

	public static function isSingleAnonInlined(
		args:Array<{name:String, opt:Bool, t:Type}>,
		cName:String,
		?meta:MetaAccess,
		hasCustomTag = false
	):Bool {
		if (args.length != 1) return false;
		return switch Context.follow(args[0].t) {
			case TAnonymous(_):
				if (hasCustomTag) return true;
				if (meta != null && (meta.has(":inline") || meta.has(":json"))) return true;
				args[0].name.toLowerCase() == cName.toLowerCase();
			default: false;
		};
	}

	public static function getDefaultInit(t:Type):Expr {
		var cur = t;
		while (true) {
			final followed = Context.follow(cur);
			switch followed {
				case TAbstract(a, _):
					final aRef = a.get();
					// Enum abstracts need not allow implicit conversion from their base type.
					if (aRef.meta.has(":enum")) return macro cast $e{getDefaultInit(aRef.type)};
					switch aRef.module {
						case "StdTypes":
							switch aRef.name {
								case "Int": return macro 0;
								case "Float": return macro 0.0;
								case "Bool": return macro false;
								default:
							}
						case "UInt", "haxe.UInt32":
							return macro 0;
						default:
					}
					final underlying = aRef.type;
					if (underlying == cur || underlying == followed) {
						return macro cast null;
					}
					cur = underlying;
				default:
					return macro cast null;
			}
		}
	}

	static function extractFirstMetaParam(meta:MetaAccess, name:String):Null<Expr> {
		if (!meta.has(name)) return null;
		final entry = meta.extract(name)[0];
		return if (entry.params != null && entry.params.length > 0) entry.params[0] else null;
	}

	public static function getCustomStringify(t:Type):Null<Expr> {
		return switch t {
			case TAbstract(a, _): extractFirstMetaParam(a.get().meta, ":jsonStringify");
			case TInst(c, _): extractFirstMetaParam(c.get().meta, ":jsonStringify");
			case TType(tdef, _): extractFirstMetaParam(tdef.get().meta, ":jsonStringify");
			default: null;
		};
	}

	public static function isJsonCompatible(t:Type):Bool {
		return isJsonCompatibleInternal(t, []);
	}

	static function isJsonCompatibleInternal(t:Type, seen:Array<String>):Bool {
		final followed = Context.follow(t);
		return switch followed {
			case TAbstract(a, params):
				final aRef = a.get();
				if (aRef.meta.has(":coreType") || aRef.meta.has(":enum")) return true;
				switch aRef.module {
					case "haxe.ds.Vector", "haxe.ds.Map", "haxe.DynamicAccess": return true;
					default:
				}
				final key = try getTypeKey(t) catch (e:Dynamic) TypeTools.toString(t);
				if (seen.indexOf(key) >= 0) return true;
				final newSeen = seen.concat([key]);
				for (to in aRef.to) {
					if (to.field != null
						&& isJsonCompatibleInternal(specialize(to.t, aRef, params), newSeen)) return
							true;
				}
				isJsonCompatibleInternal(specialize(aRef.type, aRef, params), newSeen);
			case TAnonymous(_): true;
			case TEnum(_): true;
			case TInst(c, _):
				final cRef = c.get();
				switch cRef.module {
					case "String", "Array", "haxe.ds.Vector", "haxe.ds.StringMap",
						"haxe.ds.IntMap", "Date", "haxe.io.Bytes": true;
					default:
						cRef.meta.has(":jsonStringify");
				}
			case TDynamic(_): true;
			default: false;
		};
	}

	static function specialize(t:Type, a:AbstractType, params:Array<Type>):Type {
		return params.length == 0 ? t : TypeTools.applyTypeParameters(t, a.params, params);
	}

	public static function findToMethod(a:AbstractType, params:Array<Type>):Null<{name:String, retType:Type}> {
		for (to in a.to) {
			if (to.field == null) continue;
			final retType = specialize(to.t, a, params);
			if (isJsonCompatible(retType)) return {name: to.field.name, retType: retType};
		}
		return null;
	}

	public static function toTypePath(e:Expr):Null<TypePath> {
		return switch e.expr {
			case EConst(CIdent(s)):
				{pack: [], name: s};
			case EField(_, _):
				final parts = ExprTools.toString(e).split(".");
				final typeName = parts.pop();
				final modOrPack = parts.length > 0 ? parts.pop() : null;
				if (modOrPack != null) {
					if (modOrPack.charAt(0) == modOrPack.charAt(0).toUpperCase()) {
						{pack: parts, name: modOrPack, sub: typeName};
					} else {
						parts.push(modOrPack);
						{pack: parts, name: typeName};
					}
				} else {
					{pack: [], name: typeName};
				}
			case ECheckType(_, TPath(p)):
				p;
			case EParenthesis(inner):
				toTypePath(inner);
			default:
				null;
		};
	}

	public static function resolveCustomTypePath(e:Expr):Null<TypePath> {
		final str = ExprTools.toString(e);
		final resolved = try Context.getType(str) catch (err:Dynamic) null;
		if (resolved != null) {
			final sct = toSafeComplexType(resolved);
			switch sct {
				case TPath(p):
					return p;
				default:
			}
		}
		return toTypePath(e);
	}

	static function namedTypeKey(name:String, params:Array<Type>):String {
		if (params.length == 0) return name;
		final args = [for (p in params) getTypeKey(p)].join(",");
		return '$name<$args>';
	}

	public static function getTypeKey(t:Type):String {
		return switch t {
			case TAnonymous(a):
				final sortedFields = a.get().fields.copy();
				sortedFields.sort((f1, f2) -> Reflect.compare(f1.name, f2.name));
				final parts = [for (f in sortedFields) {
					final jk = getJsonKey(f.meta, f.name);
					final def = if (f.meta.has(":default")) {
						final p = f.meta.extract(":default")[0].params;
						if (p != null && p.length > 0) ExprTools.toString(p[0]) else "";
					} else "";
					final name = f.isFinal ? 'final ' + f.name : f.name;
					'$name:$jk:${isFieldOptional(f)}:$def:${getTypeKey(f.type)}';
				}];
				'{' + parts.join(";") + '}';
			case TEnum(e, params): namedTypeKey(e.toString(), params);
			case TInst(c, params): namedTypeKey(c.toString(), params);
			case TAbstract(a, params): namedTypeKey(a.toString(), params);
			case TType(tdef, params): namedTypeKey(tdef.toString(), params);
			case TMono(m):
				if (m.get() != null) getTypeKey(m.get()) else "Unknown";
			case TLazy(f):
				getTypeKey(f());
			case TFun(args, ret):
				final aStr = [for (a in args) getTypeKey(a.t)].join(",");
				'($aStr)->${getTypeKey(ret)}';
			default:
				TypeTools.toString(t);
		};
	}

	public static function getGeneratedClassName(prefix:String, t:Type, ?signature:String):String {
		final hash = Md5.encode(signature ?? getTypeKey(t)).substr(0, 8);
		final baseName = switch t {
			case TEnum(_, params) | TInst(_, params) | TAbstract(_, params) | TType(_, params):
				final pStr = [for (p in params) getGeneratedTypeIdent(p)].join("_");
				getGeneratedTypeIdent(t) + (pStr.length > 0 ? "_" + pStr : "");
			case TAnonymous(a):
				final fields = a.get().fields.copy();
				fields.sort((f1, f2) -> Reflect.compare(f1.name, f2.name));
				final names = [for (f in fields.slice(0, 3)) f.name].join("_");
				"Anon" + (names.length > 0 ? "_" + names : "");
			default:
				"Type";
		};
		final safeBase = ~/[^A-Za-z0-9_]/g.replace(baseName, "_");
		return prefix + "_" + safeBase + "_" + hash;
	}

	public static function getGeneratedTypeIdent(t:Type, fallback = "T"):String {
		return switch t {
			case TEnum(e, _): e.get().name;
			case TInst(c, _): c.get().name;
			case TAbstract(a, _): a.get().name;
			case TType(tdef, _): tdef.get().name;
			default: fallback;
		};
	}
}
#end
