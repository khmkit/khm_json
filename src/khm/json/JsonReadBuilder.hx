package khm.json;

#if macro
import haxe.format.JsonParser;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import khm.json.JsonBuilderTools as Tools;

enum FromKind {
	FString;
	FInt;
	FFloat;
	FBool;
	FArray(elemType:Type);
	FAnon(t:Type);
	FEnum(t:Type);
	FAbstract(t:Type);
	FDynamic;
}

class JsonReadBuilder {
	static final MASK_BITS = 30;

	final strict = Context.defined("khm_json_strict");
	var pos:Position;
	var fields:Array<Field> = [];
	var typeMap:Map<String, String> = [];
	var funcCounter = 0;
	final recordNames = new Map<String, Bool>();

	public function new(pos:Position) {
		this.pos = pos;
	}

	public static function build(str:Expr, ?valueType:Type):Expr {
		final pos = Context.currentPos();
		final expected = Tools.followAliases(valueType ?? Context.getExpectedType(), false);
		final isUnknown = expected == null || switch Context.follow(expected) {
			case TMono(m) if (m.get() == null): true;
			default: false;
		};
		if (isUnknown) {
			Context.fatalError("Json.parse needs a known target type, e.g. var x:T = Json.parse(str)", pos);
		}

		final param = Tools.getNullParam(expected);
		final nullable = param != null && getJsonParseMeta(expected) == null;
		final t = nullable ? Tools.followAliases(param, false) : expected;
		if (nullable) checkOuterNull(t, pos);
		final reader:TypePath = {pack: ["khm", "json"], name: "JsonReader"};
		// Strict maps and enum abstracts require generated validation.
		final strict = Context.defined("khm_json_strict");
		final base = strict ? null : Tools.scalarEnumBase(t);
		final builtin = Tools.builtinRoot(base ?? t, !strict);
		if (builtin != null && getJsonParseMeta(t) == null) {
			final targetCt = Tools.toSafeComplexType(expected);
			final method = "parse" + builtin;
			final read = base == null ? macro __reader.$method() : macro cast __reader.$method();
			final value = nullable ? macro if (__reader.allowNull()) null else $read : read;
			return macro {
				final __reader = new $reader($str);
				final __result:$targetCt = $value;
				__reader.finish();
				__result;
			};
		}

		final signature = Tools.getTypeKey(t);
		final className = Tools.getGeneratedClassName("Parser", t, signature);
		final pack = ["khm", "json", "generated"];
		final fullPath = pack.concat([className]);
		final tp:TypePath = {pack: pack, name: className};

		try {
			Context.getType(fullPath.join("."));
		} catch (e:Dynamic) {
			final targetCt = Tools.toSafeComplexType(t);
			final builder = new JsonReadBuilder(pos);
			// Named aliases have a different signature from the record they wrap.
			final rootExpr = builder.genExpr(t, macro this, "", t.match(TAnonymous(_)) ? signature : null);

			// Constructor: new(src:String) super(src);
			builder.fields.push({
				name: "new",
				pos: pos,
				access: [APublic, AInline],
				kind: FFun({
					args: [{name: "src", type: macro :String}],
					ret: null,
					expr: macro super(src)
				})
			});

			// root parse method: parseRoot():targetCt
			builder.fields.push({
				name: "parseRoot",
				pos: pos,
				access: [APublic],
				kind: FFun({
					args: [],
					ret: targetCt,
					expr: macro {
						final __res = $rootExpr;
						finish();
						return __res;
					}
				})
			});

			final classDef:TypeDefinition = {
				pack: pack,
				name: className,
				pos: pos,
				meta: [{name: ":unreflective", pos: pos}],
				kind: TDClass(reader),
				fields: builder.fields
			};

			Context.defineType(classDef);
		}

		if (nullable) return macro {
			final __reader = new $tp($str);
			if (__reader.allowNull()) {
				__reader.finish();
				null;
			} else {
				__reader.parseRoot();
			}
		};
		return macro new $tp($str).parseRoot();
	}

	static function classifyFrom(t:Type):Null<FromKind> {
		final ft = Context.follow(t);
		return switch ft {
			case TAbstract(a, params):
				switch a.get().name {
					case "Int": FInt;
					case "Float": FFloat;
					case "Bool": FBool;
					case "Null": classifyFrom(params[0]);
					default: if (a.get().from.length > 0) FAbstract(t) else null;
				}
			case TInst(c, params):
				switch c.get().name {
					case "String": FString;
					case "Array": FArray(params[0]);
					default: null;
				}
			case TEnum(_, _):
				FEnum(t);
			case TAnonymous(_):
				FAnon(t);
			case TDynamic(_):
				FDynamic;
			default:
				null;
		};
	}

	static function getJsonParseMeta(t:Type):Null<Expr> {
		var meta:Null<MetaAccess> = switch t {
			case TAbstract(a, _): a.get().meta;
			case TInst(c, _): c.get().meta;
			case TEnum(e, _): e.get().meta;
			case TType(tdef, _): tdef.get().meta;
			default: null;
		};

		if (meta != null) {
			if (meta.has(":jsonParse")) {
				final entry = meta.extract(":jsonParse")[0];
				if (entry.params != null && entry.params.length > 0) {
					return entry.params[0];
				}
			}
			if (meta.has(":json")) {
				final entry = meta.extract(":json")[0];
				if (entry.params != null && entry.params.length > 0) {
					final p = entry.params[0];
					switch p.expr {
						case EFunction(_, _):
							return p;
						default:
					}
				}
			}
		}
		return null;
	}

	function genExpr(t:Type, r:Expr, path:String = "", ?recordKey:String):Expr {
		final prefix = path == "" ? "" : '$path: ';

		t = Tools.followAliases(t, false);
		// Check for @:jsonParse custom parser callback
		final customParser = getJsonParseMeta(t);
		if (customParser != null) {
			return genCustomParse(t, customParser, r, path);
		}

		// Check for Null<T>
		final nullParam = Tools.getNullParam(t);
		if (nullParam != null) {
			return genNull(nullParam, r, path);
		}

		final followed = Context.follow(t);

		return switch followed {
			case TAbstract(a, params):
				genAbstract(a.get(), params, followed, r, path);

			case TAnonymous(anonRef):
				genAnonymous(anonRef.get(), followed, r, path, t, recordKey ?? Tools.getTypeKey(followed));

			case TEnum(e, params) if (e.get().module == "haxe.ds.Either"):
				genEither(params, followed, r, path);

			case TEnum(e, params):
				genEnum(e.get(), params, followed, r, path);

			case TInst(c, params):
				final cRef = c.get();
				switch cRef.module {
					case "String":
						macro $r.parseString();
					case "Date":
						macro $r.parseDate();
					case "haxe.io.Bytes":
						macro $r.parseBytes();
					case "Array":
						genArray(params[0], followed, r, path);
					case "haxe.ds.Vector":
						genVector(params[0], followed, r, path);
					case "haxe.ds.StringMap":
						genStringMap(params[0], followed, r, path);
					case "haxe.ds.IntMap":
						genIntMap(params[0], followed, r, path);
					default:
						if (cRef.isInterface) {
							Context.error('${prefix}Cannot deserialize JSON into interface ${cRef.name}', pos);
						} else {
							Context.error('${prefix}Cannot deserialize JSON into class ${cRef.name}. Classes with methods/constructors cannot be directly mapped from JSON; use an anonymous structure or an abstract with @:from instead.', pos);
						}
				}

			case TDynamic(_):
				macro $r.parseDynamic();

			default:
				Context.error('${prefix}Unsupported JSON target type: ${TypeTools.toString(followed)}', pos);
		}
	}

	function genCustomParse(t:Type, customFunc:Expr, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(t);
		final tp = Tools.resolveCustomTypePath(customFunc);
		if (tp != null) {
			// Check if new $tp($r).parse() exists
			final probeWithR = macro new $tp($r).parse();
			final resTypeWithR = try Context.typeof(probeWithR) catch (e:Dynamic) null;
			if (resTypeWithR != null) {
				return macro(new $tp($r).parse() : $ct);
			}

			// Check if new $tp().parse(...) or new $tp(null).parse(...) exists
			var parseMethodType = try Context.typeof(macro new $tp().parse) catch (e:Dynamic)
				null;
			var useNullCtor = false;
			if (parseMethodType == null) {
				parseMethodType = try Context.typeof(macro new $tp(null).parse) catch (e:Dynamic)
					null;
				if (parseMethodType != null) useNullCtor = true;
			}

			if (parseMethodType != null) {
				switch Context.follow(parseMethodType) {
					case TFun(args, _) if (args.length > 0):
						final inType = args[0].t;
						final inner = genExpr(inType, r, path);
						return if (useNullCtor) {
							macro(new $tp(null).parse($inner) : $ct);
						} else {
							macro(new $tp().parse($inner) : $ct);
						};
					default:
				}
			}

			// Check if static $customFunc.parse(...) exists
			final staticParse = try Context.typeof(macro $customFunc.parse) catch (e:Dynamic)
				null;
			if (staticParse != null) {
				switch Context.follow(staticParse) {
					case TFun(args, _) if (args.length > 0):
						final inType = args[0].t;
						final inner = genExpr(inType, r, path);
						return macro($customFunc.parse($inner) : $ct);
					default:
				}
			}
		}

		final funcType = try Context.typeof(customFunc) catch (e:Dynamic) null;
		var argType:Null<Type> = null;

		if (funcType != null) {
			switch Context.follow(funcType) {
				case TFun(args, _) if (args.length > 0):
					argType = args[0].t;
				default:
			}
		}

		if (argType == null) {
			switch customFunc.expr {
				case EFunction(_, f) if (f.args.length > 0 && f.args[0].type != null):
					argType = try Context.resolveType(f.args[0].type, pos) catch (e:Dynamic) null;
				default:
			}
		}

		if (argType == null) {
			argType = Context.getType("Dynamic");
		}

		if (argType != null && Tools.getTypeKey(argType) == Tools.getTypeKey(t)) {
			Context.error('Infinite recursive @:jsonParse custom parse callback detected for ${TypeTools.toString(t)}', pos);
		}

		final inner = genExpr(argType, r, path);
		return macro(($customFunc)($inner) : $ct);
	}

	// A JSON null cannot distinguish an absent union from Left(null) or Right(null).
	static function checkOuterNull(t:Type, pos:Position) {
		switch t {
			case TEnum(e, [left, right])
				if (e.get().module == "haxe.ds.Either"
					&& (Tools.isNullable(left) || Tools.isNullable(right))):
				Context.error("Ambiguous Either inside a nullable value. Use a single nullable layer or a tagged enum.", pos);
			default:
		}
	}

	function genNull(innerType:Type, r:Expr, path:String):Expr {
		checkOuterNull(Tools.followAliases(innerType, false), pos);
		final inner = genExpr(innerType, r, path);
		return macro if ($r.allowNull()) null else $inner;
	}

	function genOptionValue(t:Type, r:Expr, path:String):Expr {
		if (Tools.isNullable(t)) return genExpr(t, r, path);
		return switch Context.followWithAbstracts(t) {
			case TAbstract(a, _) if (a.get().meta.has(":notNull")): genExpr(t, r, path);
			default: genNull(t, r, path);
		};
	}

	// Either has no discriminator. Choose the branch from a single JSON token.
	function eitherKind(t:Type):String {
		t = Tools.followAliases(t, false);
		if (getJsonParseMeta(t) != null)
			Context.error("Either cannot infer the input of a custom parser. Use a parser for the union.", pos);
		final inner = Tools.getNullParam(t);
		if (inner != null) return eitherKind(inner);
		return switch classifyFrom(Tools.scalarEnumBase(t) ?? t) {
			case FString: "string";
			case FInt | FFloat: "number";
			case FBool: "boolean";
			case FAnon(_): "object";
			case FArray(_): "array";
			default: Context.error('Unknown JSON kind for ${TypeTools.toString(t)} in Either. Use a parser for the union.', pos);
		};
	}

	function genEither(params:Array<Type>, t:Type, r:Expr, path:String):Expr {
		final leftKind = eitherKind(params[0]);
		final rightKind = eitherKind(params[1]);
		final nullableLeft = Tools.isNullable(params[0]);
		if (leftKind == rightKind || (nullableLeft && Tools.isNullable(params[1]))) {
			Context.error('Ambiguous Either in ${TypeTools.toString(t)}. Use a tagged enum or a custom parser.', pos);
		}
		var isLeft = switch leftKind {
			case "string": macro token == '"'.code;
			case "number": macro token == "-".code || (token >= "0".code && token <= "9".code);
			case "boolean": macro token == "t".code || token == "f".code;
			case "object": macro token == "{".code;
			default: macro token == "[".code;
		};
		if (nullableLeft) isLeft = macro token == "n".code || $isLeft;
		final left = genExpr(params[0], r, path + ".Left");
		final right = genExpr(params[1], r, path + ".Right");
		final ct = Tools.toSafeComplexType(t);
		return macro {
			final token = $r.peek();
			final result:$ct = $isLeft ? Left($left) : Right($right);
			result;
		};
	}

	function genEnum(enumRef:EnumType, params:Array<Type>, followed:Type, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(followed);
		final typeKey = Tools.getTypeKey(followed);

		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $r.$fn();
		}

		final fn = "_parseEnum_" + (funcCounter++);
		typeMap.set(typeKey, fn);

		final modParts = enumRef.module.split(".");
		final modName = modParts.pop();
		final enumExpr = if (modName != enumRef.name) {
			macro $p{modParts.concat([modName, enumRef.name])};
		} else {
			macro $p{enumRef.pack.concat([enumRef.name])};
		};

		final enumTags = Tools.enumTags(enumRef, params);
		final stringCases:Array<Case> = [];

		for (cName in enumRef.names) {
			final constr = enumRef.constructs.get(cName);
			final hasArgs = switch constr.type {
				case TFun(args, _): args.length > 0;
				default: false;
			};

			final jsonVal = Tools.getJsonKey(constr.meta, cName);

			if (!hasArgs) {
				stringCases.push({
					values: [macro $v{jsonVal}],
					expr: macro($enumExpr.$cName:$ct)
				});
			}
		}

		final localR = macro this;

		final stringBranch:Expr = if (stringCases.length > 0) {
			final errorMsg = 'valid ${enumRef.name} enum string value';
			{
				expr: ESwitch(
					macro $localR.parseString(),
					stringCases,
					macro $localR.die($v{errorMsg})
				),
				pos: pos
			};
		} else {
			macro $localR.die($v{'valid ${enumRef.name} constructor'});
		};

		final objectBranch:Expr = if (enumTags.iterator().hasNext()) {
			genTaggedEnumObject(enumRef, params, enumTags, enumExpr, ct, path);
		} else {
			genStandardEnumObject(enumRef, params, enumExpr, ct, path);
		};

		final funcBody = macro {
			if ($localR.peek() == '"'.code) {
				return $stringBranch;
			}
			$objectBranch;
		};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ct,
				expr: funcBody
			})
		});
		return macro $r.$fn();
	}

	// Both standard enums and the untagged cases of mixed enums wrap arguments in an object.
	function genEnumArguments(args:Array<{name:String, t:Type, opt:Bool}>, path:String, isOption:Bool, prefix = "") {
		final decls:Array<Expr> = [];
		final values:Array<Expr> = [];
		final checks:Array<Expr> = [];
		var match = unknownField(macro this);
		var i = args.length;
		while (i > 0) {
			final arg = args[--i];
			final name = arg.name;
			final dest = '__arg_${prefix}$name';
			final seen = '__has_arg_${prefix}$name';
			final ct = Tools.toSafeComplexType(arg.t);
			final argPath = path + "." + name;
			final parse = isOption ? genOptionValue(arg.t, macro this, argPath) : genExpr(arg.t, macro this, argPath);
			final optional = arg.opt || Tools.isNullable(arg.t);
			final init = optional ? (macro cast null) : Tools.getDefaultInit(arg.t);
			decls.push(macro var $dest:$ct = $init);
			if (strict || !optional) decls.push(macro var $seen = false);
			if (!optional) checks.push(macro if (!$i{seen}) this.die($v{'field "$name"'}));
			values.unshift(macro $i{dest});

			final check = strict ? macro if ($i{seen})
				this.invalidField("duplicate") : macro {};
			final mark = strict || !optional ? macro $i{seen} = true : macro {};
			match = macro if (this.matchKey($v{name})) {
				$check;
				$i{dest} = $parse;
				$mark;
			} else {
				$match;
			};
		}
		final read = macro {
			if (this.startObject()) {
				do {
					this.nextKey();
					$match;
				} while (this.hasMoreFields());
			}
			$b{checks};
		};
		return {decls: decls, read: read, values: values};
	}

	function emptyConstructor(r:Expr):Expr {
		if (!strict) return macro $r.skipValue();
		return macro if (!$r.allowNull()) $r.die("null for a constructor without arguments");
	}

	function genStandardEnumObject(enumRef:EnumType, params:Array<Type>, enumExpr:Expr, ct:ComplexType, path:String):Expr {
		final localR = macro this;
		var objectMatchChain:Expr = macro $localR.die($v{'valid ${enumRef.name} constructor'});
		var idx = enumRef.names.length - 1;
		while (idx >= 0) {
			final cName = enumRef.names[idx];
			final constr = enumRef.constructs.get(cName);
			final jsonKey = Tools.getJsonKey(constr.meta, cName);

			switch TypeTools.applyTypeParameters(constr.type, enumRef.params, params) {
				case TFun(args, _):
					final seenArgKeys = new Map<String, String>();
					for (a in args) {
						if (seenArgKeys.exists(a.name)) {
							Context.error('Duplicate argument name "${a.name}" in constructor $cName', constr.pos);
						}
						seenArgKeys.set(a.name, a.name);
					}

					final isInlined = Tools.isSingleAnonInlined(args, cName, constr.meta, false);

					if (isInlined) {
						final argExpr = genExpr(args[0].t, localR, path + "." + cName);
						final callExpr = macro($enumExpr.$cName($argExpr) : $ct);
						objectMatchChain = macro if ($localR.matchKey($v{jsonKey})) {
							$callExpr;
						} else {
							$objectMatchChain;
						};
					} else {
						final payload = genEnumArguments(args, '$path.$cName', enumRef.module == "haxe.ds.Option");
						final body = payload.decls;
						body.push(payload.read);
						body.push(macro($enumExpr.$cName($a{payload.values}) : $ct));
						objectMatchChain = macro if ($localR.matchKey($v{jsonKey})) {
							$b{body};
						} else {
							$objectMatchChain;
						};
					}

				default:
					final constrExpr = macro($enumExpr.$cName:$ct);
					objectMatchChain = macro if ($localR.matchKey($v{jsonKey})) {
						$e{emptyConstructor(localR)};
						$constrExpr;
					} else {
						$objectMatchChain;
					};
			}
			idx--;
		}

		return macro {
			if (!$localR.startObject()) {
				return $localR.die($v{'valid ${enumRef.name} constructor'});
			}
			$localR.nextKey();
			final __res = $objectMatchChain;
			while ($localR.hasMoreFields()) {
				$localR.nextKey();
				$e{unknownField(localR)};
			}
			return __res;
		};
	}

	static function fieldInitializer(f:ClassField):Expr {
		if (f.meta.has(":default")) {
			final args = f.meta.extract(":default")[0].params;
			if (args != null && args.length > 0) return args[0];
		}
		if (Tools.getOptionParam(f.type) != null) return macro None;
		return Tools.isFieldOptional(f) ? (macro cast null) : Tools.getDefaultInit(f.type);
	}

	function genRecordValue(f:ClassField, r:Expr, path:String):Expr {
		final option = Tools.getOptionParam(f.type);
		if (option != null) {
			final value = genOptionValue(option, r, path);
			final ct = Tools.toSafeComplexType(f.type);
			return macro(Some($value) : $ct);
		}
		if (f.meta.has(":optional") && !f.meta.has(":default") && !Tools.isNullable(f.type)) {
			return genNull(f.type, r, path);
		}
		return genExpr(f.type, r, path);
	}

	function tagCondition(tags:Map<String, String>):Expr {
		var condition:Expr = null;
		for (key => value in tags) {
			final name = "__tag_" + key;
			final check = if (value == null) {
				macro $i{name} != null;
			} else {
				final quoted = value.charAt(0) == '"';
				final expected:String = quoted ? JsonParser.parse(value) : value;
				final matches = macro $i{name} == $v{expected};
				if (strict) macro $i{"__quoted_" + key} == $v{quoted} && $matches else matches;
			};
			condition = condition == null ? check : macro $condition && $check;
		}
		return condition == null ? (macro false) : condition;
	}

	function genTaggedEnumObject(enumRef:EnumType, params:Array<Type>, enumTags:Map<String,
		Map<String, String>>, enumExpr:Expr, ct:ComplexType, path:String):Expr {
		final localR = macro this;
		final setupExprs:Array<Expr> = [];
		final keyMatches:Array<{key:String, body:Expr}> = [];

		final allTagKeys = new Map<String, Bool>();
		for (tags in enumTags) {
			for (key => value in tags) allTagKeys.set(key, value != null);
		}

		for (tagKey in allTagKeys.keys()) {
			final tagVar = "__tag_" + tagKey;
			final quoted = "__quoted_" + tagKey;
			if (strict) setupExprs.push(macro var $quoted = false);
			setupExprs.push({
				expr: EVars([{name: tagVar, type: macro :Null<String>, expr: macro null}]),
				pos: pos
			});
		}

		final fieldMap:Map<String,
			{parseExpr:Expr, typeKey:String, assignments:Array<Expr>}> = [];
		final ctorEvaluations:Array<{allowed:Array<String>, expr:Expr}> = [];

		for (cName in enumRef.names) {
			final constr = enumRef.constructs.get(cName);
			final customJsonTag = enumTags.get(cName);
			final jsonKey = Tools.getJsonKey(constr.meta, cName);
			final ctorType = TypeTools.applyTypeParameters(constr.type, enumRef.params, params);
			final allowed = if (customJsonTag == null) [jsonKey] else {
				[for (key in customJsonTag.keys()) key];
			};
			function addConstructor(expr:Expr) {
				ctorEvaluations.push({allowed: allowed, expr: expr});
			}

			if (customJsonTag != null) {
				final matchCondition = tagCondition(customJsonTag);
				switch ctorType {
					case TFun(args, _):
						final isInlined = Tools.isSingleAnonInlined(args, cName, constr.meta, true);

						if (isInlined) {
							final a0 = args[0];
							final anonRef = switch Context.follow(a0.t) {
								case TAnonymous(an): an.get();
								default: null;
							};
							final anonFields = anonRef != null ? anonRef.fields : [];
							final anonFieldExprs:Array<ObjectField> = [];
							final reqChecks:Array<Expr> = [];

							for (f in anonFields) {
								final fName = f.name;
								final fVar = '__val_${cName}_${fName}';
								final fHasVar = '__has_${cName}_${fName}';
								final fCt = Tools.toSafeComplexType(f.type);
								final fJsonKey = Tools.getJsonKey(f.meta, fName);
								allowed.push(fJsonKey);
								final fTypeKey = Tools.getTypeKey(f.type);
								final isOpt = isRecordFieldOptional(f);
								final defaultInit = fieldInitializer(f);

								setupExprs.push({
									expr: EVars([{name: fVar, type: fCt, expr: defaultInit}]),
									pos: pos
								});
								setupExprs.push({
									expr: EVars([{name: fHasVar, type: macro :Bool, expr: macro false}]),
									pos: pos
								});

								if (!fieldMap.exists(fJsonKey)) {
									final fParse = genRecordValue(f, localR, path + "." + cName + "." +
										fName);
									fieldMap.set(fJsonKey, {
										parseExpr: fParse,
										typeKey: fTypeKey,
										assignments: []
									});
								} else {
									final existing = fieldMap.get(fJsonKey);
									if (existing.typeKey != fTypeKey) {
										Context.error('Conflicting types for field "$fJsonKey" in tagged enum ${enumRef.name}: expected ${existing.typeKey}, found $fTypeKey', constr.pos);
									}
								}
								fieldMap.get(fJsonKey).assignments.push(macro {
									$i{fVar} = __parsedVal;
									$i{fHasVar} = true;
								});

								if (!isOpt) {
									reqChecks.push(macro {
										if (!$i{fHasVar}) $localR.die($v{'field "$fJsonKey" for $cName'});
									});
								}

								anonFieldExprs.push({
									field: fName,
									expr: macro $i{fVar}
								});
							}

							final anonObjectExpr:Expr = {expr: EObjectDecl(anonFieldExprs), pos: pos};
							final ctorInstExpr = macro {
								$b{reqChecks};
								($enumExpr.$cName($anonObjectExpr) : $ct);
							};

							addConstructor(macro if ($matchCondition) return $ctorInstExpr);
						} else {
							final argResults:Array<Expr> = [];
							final reqChecks:Array<Expr> = [];

							for (a in args) {
								final aName = a.name;
								final aVar = '__val_${cName}_${aName}';
								final aHasVar = '__has_${cName}_${aName}';
								final aCt = Tools.toSafeComplexType(a.t);
								final aJsonKey = aName;
								allowed.push(aJsonKey);
								final aTypeKey = Tools.getTypeKey(a.t);
								final isOpt = a.opt || Tools.isNullable(a.t);
								final defaultInit = isOpt ? (macro cast null) : Tools.getDefaultInit(a.t);

								setupExprs.push({
									expr: EVars([{name: aVar, type: aCt, expr: defaultInit}]),
									pos: pos
								});
								setupExprs.push({
									expr: EVars([{name: aHasVar, type: macro :Bool, expr: macro false}]),
									pos: pos
								});

								if (!fieldMap.exists(aJsonKey)) {
									final aParse = genExpr(a.t, localR, path + "." + cName + "." +
										aName);
									fieldMap.set(aJsonKey, {
										parseExpr: aParse,
										typeKey: aTypeKey,
										assignments: []
									});
								} else {
									final existing = fieldMap.get(aJsonKey);
									if (existing.typeKey != aTypeKey) {
										Context.error('Conflicting types for field "$aJsonKey" in tagged enum ${enumRef.name}: expected ${existing.typeKey}, found $aTypeKey', constr.pos);
									}
								}
								fieldMap.get(aJsonKey).assignments.push(macro {
									$i{aVar} = __parsedVal;
									$i{aHasVar} = true;
								});

								if (!isOpt) {
									reqChecks.push(macro {
										if (!$i{aHasVar}) $localR.die($v{'field "$aJsonKey" for $cName'});
									});
								}

								argResults.push(macro $i{aVar});
							}

							final ctorInstExpr = macro {
								$b{reqChecks};
								($enumExpr.$cName($a{argResults}) : $ct);
							};

							addConstructor(macro if ($matchCondition) return $ctorInstExpr);
						}

					default:
						final constrExpr = macro($enumExpr.$cName:$ct);
						addConstructor(macro if ($matchCondition) return $constrExpr);
				}
			} else {
				// Untagged constructor in mixed enum
				final hasCtorVar = '__has_ctor_${cName}';
				setupExprs.push({
					expr: EVars([{name: hasCtorVar, type: macro :Bool, expr: macro false}]),
					pos: pos
				});

				switch ctorType {
					case TFun(args, _):
						final isInlined = Tools.isSingleAnonInlined(args, cName, constr.meta, false);
						if (isInlined) {
							final a0 = args[0];
							final aVar = '__val_ctor_${cName}';
							final aCt = Tools.toSafeComplexType(a0.t);
							final aParse = genExpr(a0.t, localR, path + "." + cName);

							setupExprs.push({
								expr: EVars([{name: aVar, type: aCt, expr: macro cast null}]),
								pos: pos
							});

							keyMatches.push({
								key: jsonKey,
								body: macro {
									$i{aVar} = $aParse;
									$i{hasCtorVar} = true;
								}
							});

							addConstructor(macro if ($i{hasCtorVar}) return
								($enumExpr.$cName($i{aVar}) : $ct));
						} else {
							final payload = genEnumArguments(args, '$path.$cName', false, cName + "_");
							for (decl in payload.decls) setupExprs.push(decl);
							keyMatches.push({
								key: jsonKey,
								body: macro {
									$e{payload.read};
									$i{hasCtorVar} = true;
								}
							});
							addConstructor(macro if ($i{hasCtorVar}) return
								($enumExpr.$cName($a{payload.values}) : $ct));
						}

					default:
						keyMatches.push({
							key: jsonKey,
							body: macro {
								$e{emptyConstructor(localR)};
								$i{hasCtorVar} = true;
							}
						});
						addConstructor(macro if ($i{hasCtorVar}) return ($enumExpr.$cName:$ct));
				}
			}
		}

		for (tagKey => hasValue in allTagKeys) {
			if (fieldMap.exists(tagKey)) continue;
			final tagVar = "__tag_" + tagKey;
			final bodyExpr = if (!hasValue) macro {
				$localR.skipValue();
				$i{tagVar} = "";
			} else if (strict) macro {
				$i{"__quoted_" + tagKey} = $localR.peek() == '"'.code;
				$i{tagVar} = $localR.readTag();
			} else macro $i{tagVar} = $localR.readTag();
			keyMatches.push({
				key: tagKey,
				body: bodyExpr
			});
		}

		for (fJsonKey => fEntry in fieldMap) {
			final pExpr = fEntry.parseExpr;
			final assigns = fEntry.assignments;
			final tagVar = "__tag_" + fJsonKey;
			final setTagExpr = if (allTagKeys.exists(fJsonKey)) macro $i{tagVar} = "" else
				macro {};
			keyMatches.push({
				key: fJsonKey,
				body: macro {
					$setTagExpr;
					final __parsedVal = $pExpr;
					$b{assigns};
				}
			});
		}

		// The discriminator may come last. Record keys as they arrive, then
		// only consider constructors that accept every key in the object.
		var loopKeyMatchChain = unknownField(localR);
		var kIdx = keyMatches.length - 1;
		while (kIdx >= 0) {
			final km = keyMatches[kIdx];
			var kmBody = km.body;
			if (strict) {
				final name = "__seen_" + Std.int(kIdx / MASK_BITS);
				if (kIdx % MASK_BITS == 0) setupExprs.push(macro var $name = 0);
				kmBody = trackField(name, kIdx % MASK_BITS, kmBody);
			}
			loopKeyMatchChain = macro if ($localR.matchKey($v{km.key})) {
				$kmBody;
			} else {
				$loopKeyMatchChain;
			};
			kIdx--;
		}

		final fullBody:Array<Expr> = [];
		fullBody.push(macro if (!$localR.startObject()) return
			$localR.die($v{'valid ${enumRef.name} object'}));
		for (e in setupExprs) fullBody.push(e);
		fullBody.push(macro while (true) {
			$localR.nextKey();
			$loopKeyMatchChain;
			if (!$localR.hasMoreFields()) break;
		});
		for (ctor in ctorEvaluations) {
			var expr = ctor.expr;
			if (strict) {
				var disallowed = 0;
				for (i in 0...keyMatches.length) {
					final bit = i % MASK_BITS;
					if (!ctor.allowed.contains(keyMatches[i].key)) disallowed |= 1 << bit;
					if (bit == MASK_BITS - 1 || i == keyMatches.length - 1) {
						final name = "__seen_" + Std.int(i / MASK_BITS);
						if (disallowed != 0) expr = macro if (($i{name} & $v{disallowed}) == 0) $expr;
						disallowed = 0;
					}
				}
			}
			fullBody.push(expr);
		}
		fullBody.push(macro return $localR.die($v{'valid ${enumRef.name} constructor'}));

		return {expr: EBlock(fullBody), pos: pos};
	}

	function genArray(elemType:Type, followed:Type, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(followed);
		final prim = Tools.getPrimitiveKind(elemType);
		if (prim != null) {
			return switch prim {
				case "Int": macro($r.parseArrayInt() : $ct);
				case "Float": macro($r.parseArrayFloat() : $ct);
				case "String": macro($r.parseArrayString() : $ct);
				case "Bool": macro($r.parseArrayBool() : $ct);
				default: throw "assert";
			};
		}

		final elemExpr = genExpr(elemType, r, path + "[]");

		return macro {
			final __arr:$ct = [];
			if ($r.startArray()) {
				while (true) {
					__arr.push($elemExpr);
					if (!$r.hasMoreElements()) {
						break;
					}
				}
			}
			__arr;
		};
	}

	function genVector(elemType:Type, followed:Type, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(followed);
		final prim = Tools.getPrimitiveKind(elemType);
		if (prim != null) {
			return switch prim {
				case "Int": macro($r.parseVectorInt() : $ct);
				case "Float": macro($r.parseVectorFloat() : $ct);
				case "String": macro($r.parseVectorString() : $ct);
				case "Bool": macro($r.parseVectorBool() : $ct);
				default: throw "assert";
			};
		}

		final elemExpr = genExpr(elemType, r, path + "[]");
		final elemCt = Tools.toSafeComplexType(elemType);

		return macro {
			final __arr:Array<$elemCt> = [];
			if ($r.startArray()) {
				while (true) {
					__arr.push($elemExpr);
					if (!$r.hasMoreElements()) {
						break;
					}
				}
			}
			haxe.ds.Vector.fromArrayCopy(__arr);
		};
	}

	function checkMapKey(map:Expr, key:Expr, r:Expr):Expr {
		if (!strict) return macro {};
		return macro if ($map.exists($key)) $r.invalidField("duplicate");
	}

	function genStringMap(valType:Type, followed:Type, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(followed);
		final prim = Tools.getPrimitiveKind(valType);
		if (prim != null && !strict) {
			return switch prim {
				case "Int": macro($r.parseStringMapInt() : $ct);
				case "Float": macro($r.parseStringMapFloat() : $ct);
				case "String": macro($r.parseStringMapString() : $ct);
				case "Bool": macro($r.parseStringMapBool() : $ct);
				default: throw "assert";
			};
		}

		final key = "stringmap:" + Tools.getTypeKey(valType);
		if (typeMap.exists(key)) {
			final fn = typeMap.get(key);
			return macro $r.$fn();
		}

		final fn = "_parseStringMap_" + (funcCounter++);
		typeMap.set(key, fn);

		final localR = macro this;
		final valExpr = genExpr(valType, localR, path + "[*]");

		final funcBody = macro {
			final __map = new haxe.ds.StringMap();
			if ($localR.startObject()) {
				while (true) {
					final __k = $localR.nextField();
					$e{checkMapKey(macro __map, macro __k, localR)};
					final __v = $valExpr;
					__map.set(__k, __v);
					if (!$localR.hasMoreFields()) {
						break;
					}
				}
			}
			return (__map : $ct);
		};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ct,
				expr: funcBody
			})
		});

		return macro $r.$fn();
	}

	function genIntMap(valType:Type, followed:Type, r:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(followed);
		final prim = Tools.getPrimitiveKind(valType);
		if (prim != null && !strict) {
			return switch prim {
				case "Int": macro($r.parseIntMapInt() : $ct);
				case "Float": macro($r.parseIntMapFloat() : $ct);
				case "String": macro($r.parseIntMapString() : $ct);
				case "Bool": macro($r.parseIntMapBool() : $ct);
				default: throw "assert";
			};
		}

		final key = "intmap:" + Tools.getTypeKey(valType);
		if (typeMap.exists(key)) {
			final fn = typeMap.get(key);
			return macro $r.$fn();
		}

		final fn = "_parseIntMap_" + (funcCounter++);
		typeMap.set(key, fn);

		final localR = macro this;
		final valExpr = genExpr(valType, localR, path + "[*]");

		final funcBody = macro {
			final __map = new haxe.ds.IntMap();
			if ($localR.startObject()) {
				while (true) {
					final __ik = $localR.nextIntKey();
					$e{checkMapKey(macro __map, macro __ik, localR)};
					final __v = $valExpr;
					__map.set(__ik, __v);
					if (!$localR.hasMoreFields()) {
						break;
					}
				}
			}
			return (__map : $ct);
		};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ct,
				expr: funcBody
			})
		});

		return macro $r.$fn();
	}

	function genDynamicAccess(elemType:Type, followed:Type, r:Expr, path:String):Expr {
		final elemExpr = genExpr(elemType, r, path + "{}");
		final ct = Tools.toSafeComplexType(followed);
		final init = strict ? macro $r.newDynamicAccess() : macro {};

		return macro {
			final __access:$ct = $init;
			if ($r.startObject()) {
				while (true) {
					final __k = $r.nextField();
					$e{checkMapKey(macro __access, macro __k, r)};
					__access.set(__k, $elemExpr);
					if (!$r.hasMoreFields()) {
						break;
					}
				}
			}
			(cast __access : $ct);
		};
	}

	function recordMethod(t:Type, path:String):String {
		final label = switch t {
			case TType(def, _): def.get().name;
			default: path == "" ? "Root" : path.split(".").pop();
		};
		final base = "_read_" + ~/[^a-zA-Z0-9_]/g.replace(label, "_");
		var name = base;
		var suffix = 2;
		while (recordNames.exists(name))
			name = base + "_" + suffix++;
		recordNames.set(name, true);
		return name;
	}

	// The writer omits None in records, but writes standalone options as enums.
	static function isRecordFieldOptional(f:ClassField):Bool {
		return Tools.isFieldOptional(f) || Tools.getOptionParam(f.type) != null;
	}

	function unknownField(r:Expr):Expr {
		return strict ? macro $r.invalidField("unknown") : macro $r.skipValue();
	}

	function trackField(name:String, index:Int, read:Expr):Expr {
		final bit = 1 << index;
		if (strict) return macro {
			$i{name} = this.mark($i{name}, $v{bit});
			$read;
		};
		return macro {
			$read;
			$i{name} |= $v{bit};
		};
	}

	// Preserve the order of missing-field checks. In strict mode track optional
	// keys separately so even null and default-valued fields can be duplicates.
	function recordMasks(anon:AnonType) {
		final masks = new Map<String, {name:String, bit:Int, keys:Array<Expr>}>();
		if (!strict && anon.fields.length < 16) return masks;

		final tracked = [for (f in anon.fields) if (!isRecordFieldOptional(f)) f];
		final requiredCount = tracked.length;
		if (strict) {
			for (f in anon.fields) if (isRecordFieldOptional(f)) tracked.push(f);
		}
		final counts = new Map<String, Int>();
		var start = 0;
		while (start < tracked.length) {
			final initial = tracked[start].name.charAt(0);
			final limit = start < requiredCount ? requiredCount : tracked.length;
			var end = start + 1;
			while (end < limit && end - start < MASK_BITS
				&& ((strict && anon.fields.length < 16) || tracked[end].name.charAt(0) == initial))
				end++;
			if (strict || end > start + 1) {
				final index = counts.get(initial) ?? 0;
				counts.set(initial, index + 1);
				final name = "seen_" + initial + (index == 0 ? "" : "_" + index);
				final keys:Array<Expr> = [];
				for (i in start...end) {
					final field = tracked[i];
					keys.push(macro $v{Tools.getJsonKey(field.meta, field.name)});
					masks.set(field.name, {name: name, bit: i - start, keys: keys});
				}
			}
			start = end;
		}
		return masks;
	}

	function genAnonymous(anon:AnonType, followed:Type, r:Expr, path:String, original:Type, typeKey:String):Expr {
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $r.$fn();
		}

		final ct = switch original {
			case TType(ref, _) if (!ref.get().isPrivate): Tools.toSafeComplexType(original);
			default: Tools.toSafeComplexType(followed);
		};
		final fn = recordMethod(original, path);
		typeMap.set(typeKey, fn);

		final localR = macro this;
		final varDecls:Array<Expr> = [];
		final requiredChecks:Array<Expr> = [];
		final resultFields:Array<ObjectField> = [];

		final masks = recordMasks(anon);
		final seenKeys = new Map<String, String>();
		for (f in anon.fields) {
			final fName = f.name;
			final fJsonKey = Tools.getJsonKey(f.meta, fName);
			if (seenKeys.exists(fJsonKey)) {
				Context.error('Duplicate JSON key "$fJsonKey" generated for fields "${seenKeys.get(fJsonKey)}" and "$fName"', f.pos);
			}
			seenKeys.set(fJsonKey, fName);

			final fVarName = "_v_" + fName;
			final isOptional = isRecordFieldOptional(f);
			final fFieldCt = if (isOptional && !f.meta.has(":default")) {
				if (Tools.isNullable(f.type)) {
					Tools.toSafeComplexType(f.type);
				} else {
					final innerCt = Tools.toSafeComplexType(f.type);
					macro :Null<$innerCt>;
				}
			} else {
				Tools.toSafeComplexType(f.type);
			};

			final defaultInit = fieldInitializer(f);
			varDecls.push(macro var $fVarName:$fFieldCt = $defaultInit);
			final mask = masks.get(fName);
			if (!isOptional && mask == null) {
				final flag = "_has_" + fName;
				varDecls.push(macro var $flag:Bool = false);
				requiredChecks.push(macro if (!$i{flag}) $localR.die($v{'field "$fJsonKey"'}));
			} else if (mask != null && mask.bit == 0) {
				final name = mask.name;
				final all = (1 << mask.keys.length) - 1;
				varDecls.push(macro var $name = 0);
				if (!isOptional) requiredChecks.push(macro if ($i{name} != $v{all})
					$localR.missingField($i{name}, $a{mask.keys}));
			}

			resultFields.push({
				field: fName,
				expr: macro $i{fVarName}
			});
		}

		// Non-ASCII key lengths can differ between the macro host and target.
		var groupByLength = anon.fields.length >= 8;
		if (groupByLength) {
			for (key in seenKeys.keys()) {
				if (~/[^\x00-\x7f]/.match(key)) {
					groupByLength = false;
					break;
				}
			}
		}
		final groups = new Map<Int, Expr>();
		final skip = unknownField(localR);
		var i = anon.fields.length - 1;
		while (i >= 0) {
			final f = anon.fields[i];
			final fName = f.name;
			final fJsonKey = Tools.getJsonKey(f.meta, fName);
			final fVarName = "_v_" + fName;
			final isOptional = isRecordFieldOptional(f);
			final fieldPath = path == "" ? fJsonKey : path + "." + fJsonKey;
			final fieldParseExpr = genRecordValue(f, localR, fieldPath);

			final mask = masks.get(fName);
			final bodyExpr = if (mask != null) {
				trackField(mask.name, mask.bit, macro $i{fVarName} = $fieldParseExpr);
			} else if (!isOptional) {
				macro {
					$i{fVarName} = $fieldParseExpr;
					$i{"_has_" + fName} = true;
				};
			} else {
				macro {
					$i{fVarName} = $fieldParseExpr;
				};
			};

			final bucket = groupByLength ? fJsonKey.length : 0;
			final next = groups.exists(bucket) ? groups.get(bucket) : skip;
			groups.set(bucket, macro if ($localR.matchKey($v{fJsonKey})) {
				$bodyExpr;
			} else {
				$next;
			});
			i--;
		}
		final cases:Array<Case> = [for (length => chain in groups) {
			values: [macro $v{length}],
			expr: chain
		}];
		final matchExpr:Expr = switch cases.length {
			case 0: skip;
			case 1: cases[0].expr;
			default: {expr: ESwitch(macro $localR.keyLen, cases, skip), pos: pos};
		};

		final objExpr = {expr: EObjectDecl(resultFields), pos: pos};

		final blockExprs:Array<Expr> = [];
		for (d in varDecls) {
			blockExprs.push(d);
		}
		blockExprs.push(macro if ($localR.startObject()) {
			while (true) {
				$localR.nextKey();
				$matchExpr;
				if (!$localR.hasMoreFields()) {
					break;
				}
			}
		});
		for (c in requiredChecks) {
			blockExprs.push(c);
		}
		blockExprs.push(macro($objExpr : $ct));

		final funcBody = macro $b{blockExprs};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ct,
				expr: macro return $funcBody
			})
		});

		return macro $r.$fn();
	}

	function checkEnumAbstract(absType:AbstractType, inner:Expr, ct:ComplexType, r:Expr):Expr {
		final values:Array<Expr> = [];
		for (field in absType.impl.get().statics.get()) {
			if (!field.meta.has(":enum")) continue;
			final init = field.expr();
			if (init == null)
				Context.error('Missing value for ${absType.name}.${field.name}', field.pos);
			final value = switch init.expr {
				case TCast(e, _): e;
				default: init;
			};
			values.push(Context.getTypedExpr(value));
		}
		if (values.length == 0) Context.error('No declared values for ${absType.name}', pos);
		final cases:Array<Case> = [{values: values, expr: macro(cast __value : $ct)}];
		final error = macro $r.die($v{'declared ${absType.name} value'});
		final check:Expr = {expr: ESwitch(macro __value, cases, error), pos: pos};
		return macro {
			final __value = $inner;
			$check;
		};
	}

	function genAbstract(absType:AbstractType, params:Array<Type>, followed:Type, r:Expr, path:String):Expr {
		final prefix = path == "" ? "" : '$path: ';

		switch absType.module {
			case "UInt", "haxe.UInt32":
				return macro $r.parseUInt();
			case "Any":
				return macro($r.parseDynamic() : Any);
			case "haxe.DynamicAccess":
				return genDynamicAccess(params[0], followed, r, path);
			case "haxe.ds.Vector":
				return genVector(params[0], followed, r, path);
			case "haxe.ds.Map":
				final keyType = Context.follow(params[0]);
				return switch keyType {
					case TAbstract(ka, _) if (ka.get().name == "Int"):
						genIntMap(params[1], followed, r, path);
					case TInst(kc, _) if (kc.get().name == "String"):
						genStringMap(params[1], followed, r, path);
					default:
						Context.error('${prefix}Map key type "${TypeTools.toString(keyType)}" is not supported for JSON deserialization. Only String and Int keys are supported.', pos);
				};
			default:
		}

		if (absType.meta.has(":coreType")) {
			return switch absType.name {
				case "Int": macro $r.parseInt();
				case "Float": macro $r.parseFloat();
				case "Bool": macro $r.parseBool();
				default:
					final ct = Tools.toSafeComplexType(followed);
					macro(cast $r.parseString() : $ct);
			};
		}

		// Enum abstract (e.g. enum abstract E(String) or @:enum abstract E(Int))
		if (absType.meta.has(":enum")) {
			final inner = genExpr(absType.type, r, path);
			final ct = Tools.toSafeComplexType(followed);
			if (strict) return checkEnumAbstract(absType, inner, ct, r);
			return macro(cast $inner : $ct);
		}

		final typeKey = Tools.getTypeKey(followed);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $r.$fn();
		}

		final candidates:Array<{kind:FromKind, type:Type}> = [];
		var hasString = false;
		var hasEnum = false;

		for (from in absType.from) {
			final source = params.length == 0 ? from.t : TypeTools.applyTypeParameters(from.t, absType.params, params);
			final kind = classifyFrom(source);
			if (kind != null) {
				candidates.push({kind: kind, type: source});
				if (kind == FString) hasString = true;
				switch kind {
					case FEnum(_):
						hasEnum = true;
					default:
				}
			}
		}

		if (candidates.length == 0) {
			Context.error('${prefix}No JSON-compatible @:from found for abstract ${absType.name}', pos);
		}

		if (hasString && hasEnum) {
			Context.error('${prefix}Abstract ${absType.name} has conflicting @:from for both String and Enum.', pos);
		}

		final ct = Tools.toSafeComplexType(followed);
		final fn = "_parseAbs_" + (funcCounter++);
		typeMap.set(typeKey, fn);

		final localR = macro this;
		final multiExpr = if (candidates.length == 1) {
			genSingleFrom(candidates[0], ct, localR, path);
		} else {
			genMultiFrom(candidates, ct, localR, path);
		};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ct,
				expr: macro return $multiExpr
			})
		});

		return macro $r.$fn();
	}

	function genSingleFrom(candidate:{kind:FromKind, type:Type}, ct:ComplexType, r:Expr, path:String):Expr {
		final singleExpr = switch candidate.kind {
			case FAnon(anonT): genExpr(anonT, r, path);
			case FArray(_): genExpr(candidate.type, r, path);
			case FEnum(enumT): genExpr(enumT, r, path);
			case FAbstract(absT): genExpr(absT, r, path);
			case FString: macro $r.parseString();
			case FInt: macro $r.parseInt();
			case FFloat: macro $r.parseFloat();
			case FBool: macro $r.parseBool();
			case FDynamic: macro $r.parseDynamic();
		};
		return macro($singleExpr : $ct);
	}

	function genMultiFrom(candidates:Array<{kind:FromKind, type:Type}>, ct:ComplexType, r:Expr, path:String):Expr {
		final cases:Array<Case> = [];

		var hasInt = false;
		var hasFloat = false;
		var hasDynamic = false;
		var preferRecord = false;

		for (c in candidates) {
			switch c.kind {
				case FInt:
					hasInt = true;
				case FFloat:
					hasFloat = true;
				case FDynamic:
					hasDynamic = true;
				case FAnon(_):
					// An underlying abstract may omit fields declared by an explicit @:from.
					preferRecord = strict;
				default:
			}
		}

		var enumCase:Case = null;
		var hasStringCase = false;
		var hasObjectCase = false;
		var hasArrayCase = false;
		var hasBoolCase = false;

		for (c in candidates) {
			switch c.kind {
				case FString if (!hasStringCase):
					hasStringCase = true;
					cases.push({
						values: [macro '"'.code],
						expr: macro(($r.parseString() : String) : $ct)
					});
				case FEnum(enumT) if (!hasStringCase):
					hasStringCase = true;
					final enumExpr = genExpr(enumT, r, path);
					enumCase = {
						values: [macro '"'.code],
						expr: macro($enumExpr : $ct)
					};
					cases.push(enumCase);
				case FBool if (!hasBoolCase):
					hasBoolCase = true;
					cases.push({
						values: [macro "t".code, macro "f".code],
						expr: macro(($r.parseBool() : Bool) : $ct)
					});
				case FArray(_) if (!hasArrayCase):
					hasArrayCase = true;
					final arrExpr = genExpr(c.type, r, path);
					cases.push({
						values: [macro "[".code],
						expr: macro($arrExpr : $ct)
					});
				case FAnon(anonT) if (!hasObjectCase):
					hasObjectCase = true;
					final anonExpr = genExpr(anonT, r, path);
					cases.push({
						values: [macro "{".code],
						expr: macro($anonExpr : $ct)
					});
				case FAbstract(absT) if (!hasObjectCase && !preferRecord):
					hasObjectCase = true;
					final absExpr = genExpr(absT, r, path);
					cases.push({
						values: [macro "{".code],
						expr: macro($absExpr : $ct)
					});
				default:
			}
		}

		// Parameterized and tagged constructors use objects. Keep an existing
		// record, abstract or Dynamic conversion in charge when it accepts objects.
		if (enumCase != null && !hasObjectCase && !hasDynamic)
			enumCase.values.push(macro "{".code);

		if (hasInt || hasFloat) {
			final digitCases = [
				macro "-".code,
				macro "0".code,
				macro "1".code,
				macro "2".code,
				macro "3".code,
				macro "4".code,
				macro "5".code,
				macro "6".code,
				macro "7".code,
				macro "8".code,
				macro "9".code
			];
			if (hasInt && hasFloat) {
				cases.push({
					values: digitCases,
					expr: macro {
						if ($r.looksLikeFloat()) {
							(($r.parseFloat() : Float) : $ct);
						} else {
							(($r.parseInt() : Int) : $ct);
						}
					}
				});
			} else if (hasFloat) {
				cases.push({
					values: digitCases,
					expr: macro(($r.parseFloat() : Float) : $ct)
				});
			} else {
				cases.push({
					values: digitCases,
					expr: macro(($r.parseInt() : Int) : $ct)
				});
			}
		}

		final defaultExpr = if (hasDynamic) {
			macro(($r.parseDynamic() : Dynamic) : $ct);
		} else {
			macro $r.die("valid value");
		};

		final switchExpr:Expr = {
			expr: ESwitch(
				macro $r.peek(),
				cases,
				defaultExpr
			),
			pos: pos
		};

		return macro($switchExpr : $ct);
	}
}
#end
