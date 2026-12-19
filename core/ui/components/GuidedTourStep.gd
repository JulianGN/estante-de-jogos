class_name GuidedTourStep
extends RefCounted
## Definição tipada de uma etapa do Tour Guiado da Central de Ajuda.

var id: String = ""
var title: String = ""
var body: String = ""
var target: Control = null
var padding: float = 10.0
var preferred_side: String = "auto"


static func create(
	p_id: String,
	p_title: String,
	p_body: String,
	p_target: Control = null,
	p_padding: float = 10.0,
	p_preferred_side: String = "auto",
) -> GuidedTourStep:
	var step: GuidedTourStep = GuidedTourStep.new()
	step.id = p_id.strip_edges()
	step.title = p_title.strip_edges()
	step.body = p_body.strip_edges()
	step.target = p_target
	step.padding = maxf(0.0, p_padding)
	step.preferred_side = p_preferred_side
	return step
