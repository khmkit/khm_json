package khm.json;

#if macro
import haxe.format.JsonPrinter;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import khm.json.JsonBuilderTools as Tools;

class JsonWriteBuilder {
	var pos:Position;
	var fields:Array<Field> = [];
	var typeMap:Map<String, String> = [];
	final arrayWrites = new Map<String, {body:Expr, use:Expr, value:Expr}>();
	final methodNames = new Map<String, Bool>();

	public function new(pos:Position) {
		this.pos = pos;
	}

	public static function build(valExpr:Expr, ?valueType:Type):Expr {
		final pos = Context.currentPos();
		final t = Tools.followAliases(valueType ?? Context.typeof(valExpr), true);
		final isUnknown = t == null || switch Context.follow(t) {
			case TMono(m) if (m.get() == null): true;
			default: false;
		};
		if (isUnknown) {
			Context.fatalError("Json.stringify needs a known type", pos);
		}

		final inner = Tools.getNullParam(t);
		if (inner != null && Tools.getCustomStringify(t) == null) {
			final write = buildRoot(Tools.followAliases(inner, true), macro __payload, pos);
			return macro {
				final __payload = $valExpr;
				if ((__payload : Dynamic) == null) "null" else $write;
			};
		}
		return buildRoot(t, valExpr, pos);
	}

	static function buildRoot(t:Type, valExpr:Expr, pos:Position):Expr {
		final writer:TypePath = {pack: ["khm", "json"], name: "JsonWriter"};
		final base = Tools.scalarEnumBase(t);
		final builtin = Tools.builtinRoot(base ?? t, true);
		if (builtin != null && Tools.getCustomStringify(t) == null) {
			final method = "write" + builtin;
			final value = if (base == null) valExpr else {
				final ct = Tools.toSafeComplexType(base);
				macro(cast $valExpr : $ct);
			};
			return macro {
				final __value = $value;
				final __writer = new $writer();
				__writer.$method(__value);
				__writer.get();
			};
		}

		final signature = Tools.getTypeKey(t);
		final className = Tools.getGeneratedClassName("Writer", t, signature);
		final pack = ["khm", "json", "generated"];
		final fullPath = pack.concat([className]);

		try {
			Context.getType(fullPath.join("."));
		} catch (e:Dynamic) {
			final targetCt = Tools.toSafeComplexType(t);
			final builder = new JsonWriteBuilder(pos);
			final localW = macro this;
			final localV = macro v;
			final rootExpr = builder.genWriteExpr(t, localV, localW, "", false, signature);

			// Constructor: new() super();
			builder.fields.push({
				name: "new",
				pos: pos,
				access: [APublic],
				kind: FFun({
					args: [],
					ret: null,
					expr: macro super()
				})
			});

			builder.fields.push({
				name: "stringify",
				pos: pos,
				access: [APublic],
				kind: FFun({
					args: [{name: "v", type: targetCt}],
					ret: macro :String,
					expr: macro {
						$rootExpr;
						return this.get();
					}
				})
			});

			Context.defineType({
				pack: pack,
				name: className,
				pos: pos,
				meta: [{name: ":unreflective", pos: pos}],
				kind: TDClass(writer),
				fields: builder.fields
			});
		}

		final tp:TypePath = {pack: pack, name: className};
		return macro new $tp().stringify($valExpr);
	}

	function genCustomStringify(t:Type, customExpr:Expr, val:Expr, w:Expr, path:String):Expr {
		final ct = Tools.toSafeComplexType(t);
		final tp = Tools.resolveCustomTypePath(customExpr);
		if (tp != null) {
			final probeCall = macro new $tp(null).prepare((cast null : $ct));
			final resType = try Context.typeof(probeCall) catch (e:Dynamic) null;
			if (resType != null) {
				final writeRes = genWriteExpr(resType, macro __res, w, path);
				return macro {
					final __res = new $tp($w).prepare($val);
					$writeRes;
				};
			} else {
				final probeCallNoArg = macro new $tp().prepare((cast null : $ct));
				final resTypeNoArg = try Context.typeof(probeCallNoArg) catch (e:Dynamic) null;
				if (resTypeNoArg != null) {
					final writeRes = genWriteExpr(resTypeNoArg, macro __res, w, path);
					return macro {
						final __res = new $tp().prepare($val);
						$writeRes;
					};
				}
			}
		}

		final transformExpr = macro($customExpr)($val);
		// The generated value is out of scope here. A caller may have an unrelated local named v.
		final probe = macro($customExpr)((cast null : $ct));
		final resultType = try Context.typeof(probe) catch (e:Dynamic) null;
		if (resultType != null && Tools.getTypeKey(resultType) != Tools.getTypeKey(t)) {
			final writeResult = genWriteExpr(resultType, macro __res, w, path);
			return macro {
				final __res = $transformExpr;
				$writeResult;
			};
		} else {
			return macro {
				final __res:Dynamic = ($customExpr)($val);
				$w.writeDynamic(__res);
			};
		}
	}

	public function genWriteExpr(t:Type, val:Expr, w:Expr, path:String = "", knownNonNull = false, ?rootKey:String):Expr {
		t = Tools.followAliases(t, true);
		final custom = Tools.getCustomStringify(t);
		if (custom != null) {
			return genCustomStringify(t, custom, val, w, path);
		}

		final nullParam = Tools.getNullParam(t);
		if (nullParam != null) {
			final innerExpr = genWriteExpr(nullParam, val, w, path);
			if (knownNonNull) return innerExpr;
			return macro if (($val : Dynamic) == null) $w.add("null") else $innerExpr;
		}

		switch t {
			case TAbstract(a, params):
				final aRef = a.get();
				return switch aRef.module {
					case "StdTypes":
						switch aRef.name {
							case "Int": macro $w.writeInt($val);
							case "Float": macro $w.writeFloat($val);
							case "Bool": macro $w.writeBool($val);
							case "Void": macro $w.add("null");
							default:
								genWriteAbstract(aRef, params, t, val, w, path, rootKey);
						}
					case "UInt", "haxe.UInt32":
						macro $w.writeUInt($val);
					case "haxe.DynamicAccess":
						final elemType = params[0];
						final elemExpr = genWriteExpr(elemType, macro __item, w, path +
							"{}");
						final elemCt = Tools.toSafeComplexType(elemType);
						macro if (($val : Dynamic) == null) $w.add("null") else {
							$w.add("{");
							var __first = true;
							final __access:haxe.DynamicAccess<$elemCt> = $val;
							for (__k in __access.keys()) {
								if (__first) __first = false;
								else $w.add(",");
								$w.writeString(__k);
								$w.add(":");
								final __item = __access.get(__k);
								$elemExpr;
							}
							$w.add("}");
						};
					case "haxe.ds.Map":
						return genWriteMap(params[0], params[1], t, val, w, path);
					default:
						genWriteAbstract(aRef, params, t, val, w, path, rootKey);
				}

			case TType(tdef, _):
				return genWriteExpr(Context.follow(t), val, w, path);

			case TInst(c, params):
				final cRef = c.get();
				switch cRef.kind {
					case KTypeParameter(_):
						return macro $w.writeDynamic($val);
					default:
				}
				switch cRef.module {
					case "String":
						return macro $w.writeString($val);
					case "Date":
						return macro $w.writeDate($val);
					case "haxe.io.Bytes":
						return macro $w.writeBytes($val);
					case "Array":
						final elemType = params[0];
						final prim = Tools.getPrimitiveKind(elemType);
						if (prim != null) {
							return switch prim {
								case "Int": macro $w.writeArrayInt($val);
								case "Float": macro $w.writeArrayFloat($val);
								case "String": macro $w.writeArrayString($val);
								case "Bool": macro $w.writeArrayBool($val);
								default: throw "assert";
							};
						}
						return genWriteArray(elemType, t, val, w, path);
					case "haxe.ds.Vector", "eval.Vector", "neko.Vector", "cpp.Vector",
						"js.Vector", "jvm.Vector", _ if (cRef.name == "Vector"):
						final elemType = params[0];
						final prim = Tools.getPrimitiveKind(elemType);
						if (prim != null) {
							return switch prim {
								case "Int": macro $w.writeVectorInt($val);
								case "Float": macro $w.writeVectorFloat($val);
								case "String": macro $w.writeVectorString($val);
								case "Bool": macro $w.writeVectorBool($val);
								default: throw "assert";
							};
						}
						final elemExpr = genWriteExpr(elemType, macro __vec[__i], w, path +
							"[]");
						return macro if (($val : Dynamic) == null) $w.add("null") else {
							$w.add("[");
							final __vec:haxe.ds.Vector<Dynamic> = (cast $val : haxe.ds.Vector<Dynamic>);
							final __len = __vec.length;
							for (__i in 0...__len) {
								if (__i > 0) $w.add(",");
								$elemExpr;
							}
							$w.add("]");
						};
					case "haxe.ds.StringMap":
						return genWriteStringMap(params[0], t, val, w, path);
					case "haxe.ds.IntMap":
						return genWriteIntMap(params[0], t, val, w, path);
					default:
						if (cRef.isInterface) return
							Context.error('Cannot serialize interface ${cRef.name}. Interfaces cannot be directly serialized to JSON.', pos);
						return
							Context.error('Cannot serialize class ${cRef.name}. Classes with methods/constructors cannot be directly mapped to JSON; use an anonymous structure, an abstract with @:to, or annotate the class with @:jsonStringify.', pos);
				}

			case TAnonymous(anonRef):
				return genWriteAnonymous(anonRef.get(), t, val, w, path, rootKey);

			case TEnum(e, params):
				return genWriteEnum(e.get(), params, t, val, w, path, rootKey);

			case TFun(args, ret) if (args.length == 0):
				final writeRet = genWriteExpr(ret, macro __lazyRes, w, path + "()");
				return macro if (($val : Dynamic) == null) $w.add("null") else {
					final __lazyRes = ($val)();
					$writeRet;
				};

			case TDynamic(_):
				return macro $w.writeDynamic($val);

			default:
				return macro $w.writeDynamic($val);
		};
	}

	// Only writers with the same label need a suffix. Register before recursing.
	function writerMethod(key:String, path:String, prefix = "_w_"):String {
		final label = ~/[^a-zA-Z0-9_]/g.replace(path.split(".").pop(), "");
		final base = prefix + (label == "" ? "Root" : label);
		var name = base;
		var suffix = 2;
		while (methodNames.exists(name))
			name = base + "_" + suffix++;
		methodNames.set(name, true);
		typeMap.set(key, name);
		return name;
	}

	function genWriteAbstract(aRef:AbstractType, params:Array<Type>, followed:Type, val:Expr, w:Expr, path:String, rootKey:Null<String>):Expr {
		final typeKey = rootKey ?? Tools.getTypeKey(followed);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $w.$fn($val);
		}

		final fn = writerMethod(typeKey, aRef.name, "_wAbs_");

		final localW = macro this;
		final ct = Tools.toSafeComplexType(followed);

		final bodyExpr = if (aRef.meta.has(":enum")) {
			final underlying = aRef.type;
			final uct = Tools.toSafeComplexType(underlying);
			final writeUnderlying = genWriteExpr(underlying, macro __unwrapped, localW, path);
			macro {
				final __unwrapped:$uct = cast val;
				$writeUnderlying;
			};
		} else {
			final toMethod = Tools.findToMethod(aRef, params);
			if (toMethod != null) {
				final fnName = toMethod.name;
				final retType = toMethod.retType;
				final writeRet = genWriteExpr(retType, macro __repVal, localW, path);
				macro {
					final __repVal = val.$fnName();
					$writeRet;
				};
			} else {
				// Unwrap abstract to its underlying type
				final underlying = params.length == 0 ? aRef.type : TypeTools.applyTypeParameters(aRef.type, aRef.params, params);
				final uct = Tools.toSafeComplexType(underlying);
				final writeUnderlying = genWriteExpr(underlying, macro __unwrapped, localW, path);
				macro {
					final __unwrapped:$uct = (cast val : $uct);
					$writeUnderlying;
				};
			}
		};

		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: "val", type: ct}],
				ret: macro :Void,
				expr: bodyExpr
			})
		});

		return macro $w.$fn($val);
	}

	function genWriteArray(elemType:Type, t:Type, val:Expr, w:Expr, path:String):Expr {
		final key = "array:" + Tools.getTypeKey(elemType);
		final cached = typeMap.get(key);
		if (cached != null) return macro $w.$cached($val);

		final ct = Tools.toSafeComplexType(t);
		// On the second use, move the loop into a method and redirect the first call.
		final first = arrayWrites.get(key);
		if (first != null) {
			final fn = writerMethod(key, Tools.getGeneratedTypeIdent(elemType, path), "_wArr_");
			first.use.expr = (macro $w.$fn(${first.value})).expr;
			fields.push({
				name: fn,
				pos: pos,
				access: [APublic],
				kind: FFun({
					args: [{name: "__arr", type: ct}],
					ret: macro :Void,
					expr: first.body
				})
			});
			return macro $w.$fn($val);
		}

		final elemExpr = genWriteExpr(elemType, macro __item, w, path + "[]");
		final body = macro if ((__arr : Dynamic) == null) $w.add("null") else {
			$w.add("[");
			var __i = 0;
			while (__i < __arr.length) {
				if (__i != 0) $w.add(",");
				final __item = __arr[__i++];
				$elemExpr;
			}
			$w.add("]");
		};
		final use = macro {
			final __arr:$ct = $val;
			$body;
		};
		// Cache the finished loop so recursion inside the element stays inline.
		arrayWrites.set(key, {body: body, use: use, value: val});
		return use;
	}

	function genWriteStringMap(valType:Type, followed:Type, val:Expr, w:Expr, path:String):Expr {
		final prim = Tools.getPrimitiveKind(valType);
		if (prim != null) {
			return switch prim {
				case "Int": macro $w.writeStringMapInt($val);
				case "Float": macro $w.writeStringMapFloat($val);
				case "String": macro $w.writeStringMapString($val);
				case "Bool": macro $w.writeStringMapBool($val);
				default: throw "assert";
			};
		}

		final typeKey = "stringmap:" + Tools.getTypeKey(valType);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro if (($val : Dynamic) == null) $w.add("null") else $w.$fn($val);
		}

		final fn = writerMethod(typeKey, path, "_wMap_");

		final localW = macro this;
		final valExpr = genWriteExpr(valType, macro __v, localW, path + "{}");

		final funcBody = macro {
			$localW.add("{");
			var __first = true;
			final __map:haxe.ds.StringMap<Dynamic> = (cast map : haxe.ds.StringMap<Dynamic>);
			for (__k => __v in __map) {
				if (__first) __first = false;
				else $localW.add(",");
				$localW.writeString(__k);
				$localW.add(":");
				$valExpr;
			}
			$localW.add("}");
		};

		final ct = Tools.toSafeComplexType(followed);
		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: "map", type: ct}],
				ret: macro :Void,
				expr: funcBody
			})
		});

		return macro if (($val : Dynamic) == null) $w.add("null") else $w.$fn($val);
	}

	function genWriteIntMap(valType:Type, followed:Type, val:Expr, w:Expr, path:String):Expr {
		final prim = Tools.getPrimitiveKind(valType);
		if (prim != null) {
			return switch prim {
				case "Int": macro $w.writeIntMapInt($val);
				case "Float": macro $w.writeIntMapFloat($val);
				case "String": macro $w.writeIntMapString($val);
				case "Bool": macro $w.writeIntMapBool($val);
				default: throw "assert";
			};
		}

		final typeKey = "intmap:" + Tools.getTypeKey(valType);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro if (($val : Dynamic) == null) $w.add("null") else $w.$fn($val);
		}

		final fn = writerMethod(typeKey, path, "_wIntMap_");

		final localW = macro this;
		final valExpr = genWriteExpr(valType, macro __v, localW, path + "{}");

		final funcBody = macro {
			$localW.add("{");
			var __first = true;
			final __map:haxe.ds.IntMap<Dynamic> = (cast map : haxe.ds.IntMap<Dynamic>);
			for (__k => __v in __map) {
				if (__first) __first = false;
				else $localW.add(",");
				$localW.writeIntKey(__k);
				$valExpr;
			}
			$localW.add("}");
		};

		final ct = Tools.toSafeComplexType(followed);
		fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: "map", type: ct}],
				ret: macro :Void,
				expr: funcBody
			})
		});

		return macro if (($val : Dynamic) == null) $w.add("null") else $w.$fn($val);
	}

	function genWriteMap(keyType:Type, valType:Type, followed:Type, val:Expr, w:Expr, path:String):Expr {
		final followedKey = Context.follow(keyType);
		final isStringKey = switch followedKey {
			case TInst(kc, _) if (kc.get().name == "String"): true;
			default: false;
		};
		final isIntKey = switch followedKey {
			case TAbstract(ka, _) if (ka.get().name == "Int"): true;
			default: false;
		};
		if (isStringKey) {
			return genWriteStringMap(valType, followed, val, w, path);
		} else if (isIntKey) {
			return genWriteIntMap(valType, followed, val, w, path);
		} else {
			Context.error('Map key type "${TypeTools.toString(keyType)}" is not supported for JSON serialization. Only String and Int keys are supported.', pos);
			return macro null;
		}
	}

	function genWriteAnonymous(anon:{fields:Array<ClassField>}, followed:Type, val:Expr, w:Expr, path:String, rootKey:Null<String>):Expr {
		final fields = anon.fields;
		if (fields.length == 0) {
			return macro if (($val : Dynamic) == null) $w.add("null") else $w.add("{}");
		}

		final typeKey = rootKey ?? Tools.getTypeKey(followed);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $w.$fn($val);
		}

		final fn = writerMethod(typeKey, path);

		final ct = Tools.toSafeComplexType(followed);
		final localW = macro this;
		final localVal = macro val;

		final members = new ObjectFields(this);
		final seenKeys = new Map<String, String>();
		for (f in fields) {
			final fName = f.name;
			final jsonKey = Tools.getJsonKey(f.meta, fName);
			if (seenKeys.exists(jsonKey)) {
				Context.error('Duplicate JSON key "$jsonKey" generated for fields "${seenKeys.get(jsonKey)}" and "$fName"', f.pos);
			}
			seenKeys.set(jsonKey, fName);

			final value = macro @:privateAccess $localVal.$fName;
			final fieldPath = path + "." + fName;
			members.addField(jsonKey, f, value, fieldPath);
		}

		this.fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: "val", type: ct}],
				ret: macro :Void,
				expr: macro if (($localVal : Dynamic) == null) $localW.add("null") else
					$e{members.finish()}
			})
		});

		return macro $w.$fn($val);
	}

	function genWriteEnum(enumRef:EnumType, params:Array<Type>, followed:Type, val:Expr, w:Expr, path:String, rootKey:Null<String>):Expr {
		// Special handling for Either<L, R>
		if (enumRef.module == "haxe.ds.Either") {
			final writeLeft = genWriteExpr(params[0], macro __l, w, path + ".Left");
			final writeRight = genWriteExpr(params[1], macro __r, w, path +
				".Right");
			final ct = Tools.toSafeComplexType(followed);
			return macro switch ($val : $ct) {
				case null: $w.add("null");
				case Left(__l): $writeLeft;
				case Right(__r): $writeRight;
			};
		}

		final typeKey = rootKey ?? Tools.getTypeKey(followed);
		if (typeMap.exists(typeKey)) {
			final fn = typeMap.get(typeKey);
			return macro $w.$fn($val);
		}

		final fn = writerMethod(typeKey, enumRef.name, "_wEnum_");

		final ct = Tools.toSafeComplexType(followed);
		final localW = macro this;
		final localVal = macro val;

		final enumTags = Tools.enumTags(enumRef, params, true);
		final cases:Array<Case> = [];

		for (cName in enumRef.names) {
			final constr = enumRef.constructs.get(cName);
			final customJsonTag = enumTags.get(cName);
			final jsonName = Tools.getJsonKey(constr.meta, cName);

			switch TypeTools.applyTypeParameters(constr.type, enumRef.params, params) {
				case TFun(args, _):
					if (customJsonTag != null) {
						final tagInfo = Tools.formatTagPrefix(customJsonTag);
						final members = new ObjectFields(this, tagInfo.prefix, tagInfo.count > 0);

						final argPatterns:Array<Expr> = [];

						final isSingleAnonInlined = Tools.isSingleAnonInlined(args, cName, constr.meta, customJsonTag != null);

						if (isSingleAnonInlined) {
							final a0 = args[0];
							final aVar = "__arg_" + a0.name;
							argPatterns.push(macro $i{aVar});
							final anonRef = switch Context.follow(a0.t) {
								case TAnonymous(an): an.get();
								default: null;
							};
							if (anonRef != null) {
								for (f in anonRef.fields) {
									final fName = f.name;
									final fVar = macro @:privateAccess $i{aVar}.$fName;
									final key = Tools.getJsonKey(f.meta, fName);
									members.addField(key, f, fVar, path + "." + cName + "." + fName,
										Tools.isPresenceMarker(customJsonTag, key));
								}
							}
						} else {
							for (a in args) {
								final aName = a.name;
								final aVar = "__arg_" + aName;
								argPatterns.push(macro $i{aVar});

								final optional = (a.opt || Tools.isNullable(a.t))
									&& !Tools.isPresenceMarker(customJsonTag, aName);
								members.add(aName, a.t, macro $i{aVar}, path + "." + cName + "." +
									aName, optional);
							}
						}

						cases.push({
							values: [macro $i{cName}($a{argPatterns})],
							expr: members.finish()
						});
					} else if (args.length == 1) {
						final a = args[0];
						final aName = a.name;
						final aVar = "__arg_" + aName;
						final writeArg = genWriteExpr(a.t, macro $i{aVar}, localW, path + "." +
							cName + "." + aName);

						final isAnon = Tools.isSingleAnonInlined(args, cName, constr.meta, false);

						final caseExpr = if (isAnon) {
							macro {
								$localW.add($v{"{" + Tools.keyPrefix(jsonName)});
								$writeArg;
								$localW.add("}");
							};
						} else {
							final keyPrefix = "{" + Tools.keyPrefix(jsonName) + "{" +
								Tools.keyPrefix(aName);
							macro {
								$localW.add($v{keyPrefix});
								$writeArg;
								$localW.add("}}");
							};
						};

						cases.push({
							values: [macro $i{cName}($i{aVar})],
							expr: caseExpr
						});
					} else {
						final argPatterns:Array<Expr> = [];
						final opening = "{" + Tools.keyPrefix(jsonName) + "{";
						final members = new ObjectFields(this, opening);

						for (a in args) {
							final aName = a.name;
							final aVar = "__arg_" + aName;
							argPatterns.push(macro $i{aVar});

							final optional = a.opt || Tools.isNullable(a.t);
							members.add(aName, a.t, macro $i{aVar}, path + "." + cName + "." +
								aName, optional);
						}

						cases.push({
							values: [macro $i{cName}($a{argPatterns})],
							expr: members.finish("}}")
						});
					}

				default:
					final outputStr = if (customJsonTag != null) {
						Tools.formatTagObject(customJsonTag);
					} else if (constr.meta.has(":json")) {
						final jKey = Tools.getJsonKey(constr.meta, cName);
						JsonPrinter.print(jKey);
					} else {
						JsonPrinter.print(cName);
					};

					cases.push({
						values: [macro $i{cName}],
						expr: macro $localW.add($v{outputStr})
					});
			}
		}

		final switchExpr:Expr = {
			expr: ESwitch(localVal, cases, null),
			pos: pos
		};

		this.fields.push({
			name: fn,
			pos: pos,
			access: [APublic],
			kind: FFun({
				args: [{name: "val", type: ct}],
				ret: macro :Void,
				expr: macro if (($localVal : Dynamic) == null) $localW.add("null") else
					$switchExpr
			})
		});

		return macro $w.$fn($val);
	}
}

// Collects the expressions for one JSON object at macro time.
private class ObjectFields {
	final exprs:Array<Expr> = [];
	final builder:JsonWriteBuilder;
	final opening:String;
	var hasRequired:Bool;

	public function new(builder:JsonWriteBuilder, opening = "{", hasRequired = false) {
		this.builder = builder;
		this.opening = opening;
		this.hasRequired = hasRequired;
	}

	public function finish(closing = "}"):Expr {
		if (exprs.length == 0) return macro this.add($v{opening + closing});
		return macro {
			$b{exprs};
			this.add($v{closing});
		};
	}

	function prefix(key:String, optional:Bool):Expr {
		final name = Tools.keyPrefix(key);
		final next = "," + name;
		if (exprs.length == 0) {
			if (!optional) {
				final first = opening + (hasRequired ? next : name);
				hasRequired = true;
				return macro this.add($v{first});
			}
			exprs.push(macro this.add($v{opening}));
			if (!hasRequired) exprs.push(macro var __first = true);
		}
		if (hasRequired) return macro this.add($v{next});

		// Only leading optional fields can leave the object empty.
		hasRequired = !optional;
		final write = macro this.add(__first ? $v{name} : $v{next});
		if (!optional) return write;
		return macro {
			$write;
			__first = false;
		};
	}

	public function add(key:String, t:Type, value:Expr, path:String, optional:Bool) {
		final writeKey = prefix(key, optional);
		final arg = optional ? macro __fieldVal : value;
		final writeValue = builder.genWriteExpr(t, arg, macro this, path, optional);
		final write = macro {
			$writeKey;
			$writeValue;
		};
		if (optional) {
			exprs.push(macro {
				final __fieldVal = $value;
				if ((__fieldVal : Dynamic) != null) $write;
			});
		} else {
			exprs.push(write);
		}
	}

	public function addField(key:String, f:ClassField, value:Expr, path:String, marker = false) {
		final elem = Tools.getOptionParam(f.type);
		if (elem == null) {
			add(key, f.type, value, path, Tools.isFieldOptional(f) && !marker);
			return;
		}

		final writeKey = prefix(key, true);
		final writeValue = builder.genWriteExpr(elem, macro __optVal, macro this, path);
		exprs.push(macro switch ($value) {
			case null | None:
			case Some(__optVal):
				$writeKey;
				$writeValue;
		});
	}
}
#end
