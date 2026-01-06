# ==================================================
# 1. CONFIGURACIÓN Y COMUNICACIÓN (REQUISITOS PREVIOS)
# ==================================================
def get-headers [] {
    {
        "x-api-user": "b9d379af-6088-47d0-8758-f7dfab90a985"
        "x-api-key": "9ffcb37a-3457-4d5c-9168-b658ef15ef8a"
        "x-client": "fpacheco-habitica-cli:b9d379af-6088-47d0-8758-f7dfab90a985"
        "Content-Type": "application/json"
    }
}

def api-get [endpoint: string] {
    try { 
        http get $"https://habitica.com/api/v3/($endpoint)" --headers (get-headers)
    } catch { { success: false, data: null } }
}

def api-post [endpoint: string body: any] {
    let b = if ($body | is-empty) { "" } else { $body | to json }
    try { 
        http post $"https://habitica.com/api/v3/($endpoint)" $b --headers (get-headers)
    } catch { |e| { success: false, message: ($e | get -o msg) } }
}

# ==================================================
# 2.2.1. ESTADÍSTICAS DEL USUARIO (CON BONUS)
# ==================================================
def "h stats" [] {
    let res_u = (api-get "user")
    if ($res_u | get -o success) != true { return "Error de conexión." }
    let u = $res_u.data
    
    let res_t = (api-get "tasks/user")
    let t = if ($res_t | get -o success) == true { $res_t.data } else { [] }

    {
        Nombre: ($u | get -o profile | get -o name)
        Nivel: ($u | get -o stats | get -o lvl)
        Clase: ($u | get -o stats | get -o class | default "Sin clase")
        HP: $"($u.stats.hp | math round)/($u.stats.maxHealth)"
        XP: $"($u.stats.exp | math round)/($u.stats.toNextLevel)"
        MP: $"($u.stats.mp | math round)/($u.stats.maxMP)"
        "Dailys pendientes": ($t | where type == "daily" and ($it | get -o completed) == false | length)
        "Todos pendientes": ($t | where type == "todo" and ($it | get -o completed) == false | length)
        "Login hoy (cron)": ($u | get -o flags | get -o cronCalled | default false)
    } # Retornamos registro para que Nushell lo tabule automáticamente
}

# ==================================================
# 2.2.2. LISTAR TAREAS
# ==================================================
def "h ls" [
    tipo?: string
    --pending (-p)
    --now (-n)
    --no-id (-i)
] {
    let res = (api-get "tasks/user")
    if ($res | get -o success) != true { return "Error al obtener tareas." }
    mut tasks = $res.data

    if $tipo != null {
        let t = ($tipo | str replace "s" "" | str downcase)
        $tasks = ($tasks | where type == $t)
    }

    if $pending {
        $tasks = ($tasks | where ($it | get -o completed) == false)
    }

    if $now {
        $tasks = ($tasks | where ($it | get -o isDue) == true)
    }

    let cols = if $no_id { [text type notes createdAt] } else { [id text type notes createdAt] }
    $tasks | select ...$cols
}

# ==================================================
# 2.2.3. GESTIÓN DE TAREAS
# ==================================================

def "h add" [tipo: string] {
    let texto = (input "Texto de la tarea: ")
    mut body = { text: $texto, type: $tipo }

    if $tipo == "todo" {
        let date = (input "Fecha vencimiento (YYYY-MM-DD) o Enter para saltar: ")
        if ($date | is-not-empty) { $body = ($body | insert date $date) }
    }

    if $tipo == "daily" {
        let freq = (["daily", "weekly"] | input list "Frecuencia:")
        $body = ($body | insert frequency $freq)
    }

    let r = (api-post "tasks/user" $body)
    if ($r | get -o success) == true { "Añadida con éxito." } else { "Error al añadir." }
}

def "h complete" [] {
    let tasks = (api-get "tasks/user").data | where type in ["daily", "todo"] and ($it | get -o completed) == false
    let sel = ($tasks | select id text | input list "Selecciona tarea a completar:")
    if $sel != null { 
        let r = (api-post $"tasks/($sel.id)/score/up" {})
        if ($r | get -o success) == true { "¡Tarea completada!" } else { "Error." }
    }
}

def "h score-habit" [] {
    let habits = (api-get "tasks/user").data | where type == "habit"
    let sel = ($habits | select id text | input list "Selecciona hábito:")
    if $sel == null { return }
    let dir = (["up", "down"] | input list "Sentido:")
    if $dir != null { api-post $"tasks/($sel.id)/score/($dir)" {} }
}

def "h del" [] {
    let tasks = (api-get "tasks/user").data
    let sel = ($tasks | select id text | input list "Selecciona para ELIMINAR:")
    
    if $sel != null { 
        try {
            http delete $"https://habitica.com/api/v3/tasks/($sel.id)" --headers (get-headers)
            "Tarea eliminada con éxito."
        } catch {
            "Error: No tienes permisos para borrar esta tarea (ej. es una tarea del sistema)."
        }
    }
}

# ==================================================
# 2.2.4. HABILIDADES Y MAGIA (CON BONUS)
# ==================================================
def get-available-skills [] {
    let u_res = (api-get "user")
    let u = $u_res.data
    let content = (api-get "content").data.spells
    let skills = ($content | get -o $u.stats.class)
    if $skills == null { return null }
    $skills | transpose id info | select info.text info.mana id | rename nombre mana id
}

def "h skill" [nombre?: string] {
    let s = (get-available-skills)
    if $s == null { return "Nivel insuficiente." }
    let sel = if $nombre == null { $s | input list "Hechizo:" } else { $s | where nombre =~ $nombre | first }
    if $sel == null { return }
    
    mut endpoint = $"user/class/cast/($sel.id)"
    if $sel.id == "smash" {
        let t = (api-get "tasks/user").data | where type != "reward"
        let target = ($t | select id text | input list "Selecciona objetivo:")
        if $target == null { return }
        $endpoint = $"($endpoint)?targetId=($target.id)"
    }
    
    let res = (api-post $endpoint {})
    if ($res | get -o success) == true { "Hechizo lanzado." } else { "Error: Posiblemente maná insuficiente." }
}

def "h skill-max" [] {
    let s = (get-available-skills)
    if ($s | is-empty) { return "No hay habilidades disponibles." }
    
    let sel = ($s | input list "Ráfaga de (MAX):")
    if $sel == null { return }

    mut endpoint = $"user/class/cast/($sel.id)"
    if $sel.id == "smash" {
        let t = (api-get "tasks/user").data | where type != "reward"
        let target = ($t | select id text | input list "Objetivo ráfaga:")
        if $target == null { return }
        $endpoint = $"($endpoint)?targetId=($target.id)"
    }
    
    # Obtenemos el mana inicial de forma segura
    mut mp = ((api-get "user").data | get -o stats | get -o mp | default 0)
    mut count = 0
    
    while $mp >= $sel.mana {
        let r = (api-post $endpoint {})
        
        # Si la API falla o no hay exito, salimos del bucle
        if ($r | get -o success) != true { break }
        
        # Extraemos el nuevo MP de la respuesta de forma ultra segura
        let nuevo_mp = ($r | get -o data | get -o stats | get -o mp)
        
        if $nuevo_mp == null { 
            # Si la respuesta no traia el MP, consultamos al usuario de nuevo
            $mp = ((api-get "user").data | get -o stats | get -o mp | default 0)
        } else {
            $mp = $nuevo_mp
        }
        
        $count = ($count + 1)
        print $"Lanzamiento ($count) exitoso. MP restante: ($mp)"
    }
    
    if $count > 0 {
        $"Se lanzó ($sel.nombre) ($count) veces."
    } else {
        "No se pudo realizar ningún lanzamiento. Revisa tu maná."
    }
}
# ==================================================
# 2.2.5. EXTRAS (PARTY Y TIENDA)
# ==================================================
def "h party" [] {
    let res = (api-get "groups/party")
    if ($res | get -o success) != true { return "No tienes party actualmente." }
    let p = $res.data
    {
        Nombre: $p.name
        Líder: ($p | get -o leader | get -o profile | get -o name)
        Misión: ($p | get -o quest | get -o key | default "Ninguna")
    }
}

def "h buy-potion" [] {
    # Verificamos primero si la vida ya esta llena para evitar el error de red
    let stats = (api-get "user").data.stats
    if $stats.hp >= $stats.maxHealth {
        return "No puedes comprar pociones: Tu salud ya esta al maximo (50/50)."
    }

    let r = (api-post "user/buy-health-potion" {})
    
    if ($r | get -o success) == true {
        "Salud restaurada con exito."
    } else {
        # Si llega aqui, es un error real de conexion o falta de oro
        "Error: No se pudo completar la compra (Falla de red o saldo insuficiente)."
    }
}
