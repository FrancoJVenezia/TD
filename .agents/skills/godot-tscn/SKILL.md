---
name: godot-tscn
description: Reglas para escribir o editar archivos .tscn/.tres a mano sin romper escenas en silencio (parent=, ext_resource, uid, connection). Usar antes de tocar un .tscn como texto.
---

# Editar .tscn a mano (Godot 4.7)

Hay errores que Godot **no reporta**. Seguí estas reglas y después corré `python tools/ai/verificar.py res://ruta/escena.tscn`.

## Estructura
- Header: `[gd_scene format=3]`. No escribas `load_steps` (es solo una pista).
- `[ext_resource]` y `[sub_resource]` van **antes** del primer `[node]` que los usa. Si no, la escena no carga.
- Comentarios con `;`, nunca `#`. Los atributos van siempre entre comillas dobles.

## UIDs
- En un `[ext_resource]` nuevo escribí solo `path`, **sin `uid`**. Godot lo agrega cuando guarda.
- Nunca copies una línea `ext_resource` de otra escena cambiando solo el `path`: si el `uid` viejo resuelve, **carga el recurso viejo sin avisar**.
- No muevas ni renombres archivos con la shell: el `uid` sigue resolviendo y el `path` queda mal. Movelos desde el editor de Godot.

## Jerarquía (los errores silenciosos están acá)
1. El primer `[node]` es la raíz y **no lleva** `parent`.
2. Los hijos directos de la raíz llevan `parent="."`.
3. Más abajo se usa la ruta desde la raíz, **sin el nombre de la raíz**, separada con `/`: `parent="Panel/VBox"`.
- El bloque del padre tiene que aparecer antes que el del hijo.
- Todo con `parent="."` = árbol plano. Carga sin ningún error, pero está mal.
- Nombres de hermanos repetidos: no da error y `get_node()` encuentra solo el primero.
- Si en el árbol ves un nodo con `#` en el nombre, su `parent=` estaba mal.
- Nombres de nodo: solo `[A-Za-z0-9_]`. Distingue mayúsculas.
- `%Nombre` funciona solo si el nodo tiene la línea `unique_name_in_owner = true`.
- No escribas `unique_id=` (es contabilidad interna de Godot).

## Propiedades
Una por línea debajo de su nodo: `position = Vector3(0, 1, 0)`, `script = ExtResource("1_x")`, `shape = SubResource("Box_1")`. Los arrays packed van planos: `PackedVector2Array(0, 0, 10, 10)`. Los enums son enteros. Escribí solo los valores distintos al default.

## Escenas instanciadas
`[node name="Enemy" parent="." instance=ExtResource("2_enemy")]` (sin `type`). Para sobrescribir un nodo de adentro: un bloque solo con `name` y `parent="Enemy/Hijo"`.

## [connection]
Van después de todos los nodos: `[connection signal="pressed" from="Panel/Btn" to="." method="_on_btn_pressed"]`. Si `from` o `to` incluyen el nombre de la raíz o una ruta mala, **se descarta sin avisar**.

## .tres
Header `[gd_resource type="X" format=3]`, luego los recursos y al final `[resource]` con las propiedades.
