# Comando personalizado para interactuar con Google Gemini API
# Curso: Ciencia de Datos en la terminal Linux
# Fecha: 31 dic 2025

export def main [
    prompt: string                                    # La pregunta o prompt para Gemini
   --model (-m): string = "gemini-2.5-flash"       # Modelo a utilizar
    --system (-s): string = "Eres un asistente útil y preciso. Responde de forma clara y concisa." # Instrucciones del sistema
    --temperature (-t): float = 0.7                   # Temperatura del modelo (0.0 - 2.0)
    --api-key (-k): string                            # API key (opcional si está en variable de entorno)
] {
    
    # Obtener API key de argumento o variable de entorno
    let key = if ($api_key | is-empty) {
        if ($env.GEMINI_API_KEY? | is-empty) {
            error make {
                msg: "❌ API key no encontrada"
                label: {
                    text: "Proporciona la API key con --api-key o establece la variable de entorno GEMINI_API_KEY"
                    span: (metadata $prompt).span
                }
            }
        } else {
            $env.GEMINI_API_KEY
        }
    } else {
        $api_key
    }

    # Validar que la temperatura esté en el rango correcto
    if $temperature < 0.0 or $temperature > 2.0 {
        error make {
            msg: $"❌ Temperatura inválida: ($temperature)"
            label: {
                text: "La temperatura debe estar entre 0.0 y 2.0"
            }
        }
    }

    # Construir la URL del endpoint
    let url = $"https://generativelanguage.googleapis.com/v1beta/models/($model):generateContent?key=($key)"

    # Construir el cuerpo de la petición
    let body = {
        system_instruction: {
            parts: [{
                text: $system
            }]
        }
        contents: [{
            parts: [{
                text: $prompt
            }]
        }]
        generationConfig: {
            temperature: $temperature
            maxOutputTokens: 8192
        }
    }

    # Hacer la petición HTTP POST
    print "🤖 Consultando a Gemini..."
    let response = try {
        http post $url ($body | to json) --content-type "application/json"
    } catch { |err|
        error make {
            msg: "❌ Error al conectar con la API de Gemini"
            label: {
                text: $"Detalles: ($err.msg)\nVerifica tu API key y conexión a internet"
            }
        }
    }

    # Verificar si hay error en la respuesta
    if ($response | get -o error) != null {
        error make {
            msg: $"❌ Error de la API de Gemini: ($response.error.message)"
            label: {
                text: $"Código: ($response.error.code)\nEstado: ($response.error.status)"
            }
        }
    }

    # Extraer y retornar el texto de la respuesta
    try {
        $response.candidates.0.content.parts.0.text
    } catch {
        error make {
            msg: "❌ Error al procesar la respuesta de Gemini"
            label: {
                text: "La respuesta no tiene el formato esperado"
            }
        }
    }
}

# Comando auxiliar para listar modelos disponibles
export def models [
    --api-key (-k): string  # API key opcional
] {
    let key = if ($api_key | is-empty) {
        if ($env.GEMINI_API_KEY? | is-empty) {
            error make {
                msg: "❌ API key no encontrada"
            }
        } else {
            $env.GEMINI_API_KEY
        }
    } else {
        $api_key
    }

    let url = $"https://generativelanguage.googleapis.com/v1beta/models?key=($key)"
    
    print "📋 Consultando modelos disponibles..."
    
    let response = try {
        http get $url
    } catch { |err|
        error make {
            msg: "❌ Error al obtener la lista de modelos"
            label: {
                text: $"Detalles: ($err.msg)"
            }
        }
    }
    
    $response.models 
    | where name =~ "gemini"
    | select name displayName description
    | sort-by name
}

# Comando auxiliar para información del comando
export def info [] {
    print "╔═══════════════════════════════════════════════════════════╗"
    print "║         🤖 Comando Gemini API - Información              ║"
    print "╚═══════════════════════════════════════════════════════════╝"
    print ""
    print "📝 Uso básico:"
    print '   gemini "tu pregunta aquí"'
    print ""
    print "⚙️  Opciones disponibles:"
    print "   --model (-m)        : Modelo a usar (default: gemini-1.5-flash)"
    print "   --system (-s)       : Instrucciones del sistema"
    print "   --temperature (-t)  : Creatividad 0.0-2.0 (default: 0.7)"
    print "   --api-key (-k)      : API key (si no está en $env)"
    print ""
    print "📚 Ejemplos:"
    print '   gemini "¿Qué es Nushell?"'
    print '   gemini "Explica Python" --temperature 0.9'
    print '   gemini "Escribe un poema" -m gemini-1.5-pro -t 1.5'
    print ""
    print "🔧 Comandos adicionales:"
    print "   gemini models       : Lista modelos disponibles"
    print "   gemini info         : Muestra esta información"
    print "   help gemini         : Ayuda detallada"
}
