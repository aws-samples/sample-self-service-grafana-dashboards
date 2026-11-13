{
  "title": "${title}",
  "uid": "${uid}",
  "timezone": "browser",
  "editable": true,
  "graphTooltip": 1,
  "refresh": "1m",
  "liveNow": false,
  "schemaVersion": 39,
  "time": {
    "from": "now-3h",
    "to": "now"
  },
  "timepicker": {},
  "templating": {
    "list": [
      {
        "name": "region",
        "label": "Region",
        "type": "custom",
        "current": {
          "text": "${region}",
          "value": "${region}",
          "selected": true
        },
        "options": [],
        "query": "${regions_csv}",
        "multi": false,
        "includeAll": false,
        "allowCustomValue": false
      },
      {
        "name": "account_id",
        "label": "Account",
        "type": "custom",
        "current": {
          "text": "All",
          "value": "$__all",
          "selected": true
        },
        "options": [],
        "query": "${account_id_query}",
        "includeAll": true,
        "allValue": "${account_id_all_value}",
        "allowCustomValue": false,
        "multi": false
      }
    ]
  },
  "panels": [
    {
      "type": "text",
      "title": "Scope",
      "gridPos": {
        "h": 3,
        "w": 24,
        "x": 0,
        "y": 0
      },
      "options": {
        "mode": "markdown",
        "content": "**Team:** `${team_name}`  |  **Application:** `${app_name}`  |  **Region:** `$region`\n\nScoped by tag **`${application_tag_key}` = `${application_tag_value}`** (mode: `${scope_mode}`). Only resources carrying this tag appear here. A missing resource almost always means a missing or misspelled tag \u2014 verify the tag, then wait for the next refresh; no pipeline re-run is needed.\n\nRegion selector: **${regions_csv}**. With a CloudWatch centralization rule, pick the destination Region; it holds metrics from every source account and Region the rule covers."
      },
      "transparent": true
    },
    {
      "title": "CPU Utilization (%)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 3
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"CPUUtilization\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "CPUUtilization",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "percent",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "yellow",
                "value": 70
              },
              {
                "color": "red",
                "value": 90
              }
            ]
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Database Connections \u2014 Average",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 3
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"DatabaseConnections\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "DatabaseConnections",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "none",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Database Connections \u2014 Maximum",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 11
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_quantile(1, sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"DatabaseConnections\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "DatabaseConnections",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "none",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Freeable Memory (bytes)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 11
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"FreeableMemory\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "FreeableMemory",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "bytes",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Free Storage Space (bytes)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 19
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"FreeStorageSpace\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "FreeStorageSpace",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "bytes",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Read IOPS",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 19
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"ReadIOPS\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "ReadIOPS",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "iops",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Write IOPS",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 27
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"WriteIOPS\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "WriteIOPS",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "iops",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Read Latency (s)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 27
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"ReadLatency\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "ReadLatency",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "s",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "yellow",
                "value": 0.02
              }
            ]
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Write Latency (s)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 35
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"WriteLatency\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "WriteLatency",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "s",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "yellow",
                "value": 0.02
              }
            ]
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Replica Lag (s)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 35
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_quantile(1, sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"ReplicaLag\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "ReplicaLag",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Only published by read replicas. Empty on a standalone instance.",
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "s",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "noValue": "no read replica"
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Swap Usage (bytes)",
      "gridPos": {
        "h": 5,
        "w": 12,
        "x": 0,
        "y": 43
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_quantile(1, sum by (\"DBInstanceIdentifier\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"SwapUsage\", \"@instrumentation.@name\"=\"cloudwatch.aws/rds\", \"DBInstanceIdentifier\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{DBInstanceIdentifier}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/RDS",
          "metricName": "SwapUsage",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "stat",
      "fieldConfig": {
        "defaults": {
          "unit": "bytes",
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "red",
                "value": 1
              }
            ]
          },
          "color": {
            "mode": "thresholds"
          },
          "noValue": "0"
        },
        "overrides": []
      },
      "options": {
        "reduceOptions": {
          "calcs": [
            "lastNotNull"
          ],
          "fields": "",
          "values": false
        },
        "orientation": "auto",
        "textMode": "auto",
        "colorMode": "value",
        "graphMode": "area",
        "justifyMode": "auto"
      },
      "pluginVersion": "10.4.0"
    }
  ],
  "tags": [
    "${team_name}",
    "${app_name}",
    "rds",
    "self-service"
  ]
}
