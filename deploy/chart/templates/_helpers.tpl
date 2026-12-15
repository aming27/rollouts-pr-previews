{{- define "api.name" -}}
{{- if .Values.preview.enabled -}}
{{- required "preview.id is required in preview mode" .Values.preview.id | printf "%s-%s" .Values.serviceName -}}
{{- else -}}
{{- .Values.serviceName -}}
{{- end -}}
{{- end -}}

{{- define "api.labels" -}}
app.kubernetes.io/name: {{ .Values.serviceName }}
app.kubernetes.io/instance: {{ include "api.name" . }}
demo/track: {{ if .Values.preview.enabled }}{{ .Values.preview.id }}{{ else }}stable{{ end }}
{{- end -}}

{{/* Health metric shared by the AnalysisTemplate and the preview gate AnalysisRun. */}}
{{- define "api.healthMetric" -}}
- name: health
  interval: {{ .Values.analysis.interval }}
  count: {{ .Values.analysis.count }}
  failureLimit: {{ .Values.analysis.failureLimit }}
  successCondition: result == "ok"
  provider:
    web:
      url: "{{ "{{args.base-url}}" }}/health"
      jsonPath: "{$.status}"
{{- end -}}
