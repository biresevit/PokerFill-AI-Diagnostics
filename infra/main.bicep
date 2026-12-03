param location string = resourceGroup().location
param appName string
param image string
param sqlServer string
param sqlDatabase string
param sqlUser string = 'pokerfill_ai_app'
@secure()
param sqlPassword string
@secure()
param openAIKey string
@secure()
@minLength(32)
param brokerToken string
param model string = 'gpt-6.2-sol'
param storageAccountName string
param storageResourceGroup string
@description('Principal of the GitHub deployment identity; may only update this app.')
param deployPrincipalId string

resource env 'Microsoft.App/managedEnvironments@2025-01-01' = {
  name: '${appName}-env'
  location: location
  properties: {
    workloadProfiles: [ { name: 'Consumption', workloadProfileType: 'Consumption' } ]
  }
}

resource app 'Microsoft.App/containerApps@2025-01-01' = {
  name: appName
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    environmentId: env.id
    workloadProfileName: 'Consumption'
    configuration: {
      activeRevisionsMode: 'Single'
      ingress: { external: true, targetPort: 8000, allowInsecure: false }
      secrets: [
        { name: 'broker-token', value: brokerToken }
        { name: 'openai-key', value: openAIKey }
        { name: 'sql-password', value: sqlPassword }
      ]
    }
    template: {
      containers: [
        {
          name: 'app'
          image: image
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: [
            { name: 'POKERFILL_BACKOFFICE_API', value: 'vendor/api' }
            { name: 'POKERFILL_HISTORY_BACKEND', value: 'azure-sql' }
            { name: 'POKERFILL_DIAGNOSTICS_MODE', value: 'live' }
            { name: 'POKERFILL_DIAGNOSTICS_MODEL', value: model }
            { name: 'POKERFILL_DIAGNOSTICS_COLLECT_LOGS', value: '1' }
            { name: 'POKERFILL_DIAGNOSTICS_TOKEN', secretRef: 'broker-token' }
            { name: 'OPENAI_API_KEY', secretRef: 'openai-key' }
            { name: 'BACKOFFICE_SQL_SERVER', value: sqlServer }
            { name: 'BACKOFFICE_SQL_DATABASE', value: sqlDatabase }
            { name: 'BACKOFFICE_SQL_USER', value: sqlUser }
            { name: 'BACKOFFICE_SQL_PASSWORD', secretRef: 'sql-password' }
            { name: 'POKERFILL_LOG_STORAGE_URL', value: 'https://${storageAccountName}.blob.${environment().suffixes.storage}' }
          ]
        }
      ]
      // No cost while idle. The queue is in memory: one replica at most, kept for ten minutes after the last request
      // so an investigation (five minutes at most) finishes even if its page is closed.
      scale: { minReplicas: 0, maxReplicas: 1, cooldownPeriod: 600 }
    }
  }
}

var contributorRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '358470bc-b998-42bd-ab17-a7e34c199c0f')
resource deployApp 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(app.id, deployPrincipalId, contributorRole)
  scope: app
  properties: { principalId: deployPrincipalId, principalType: 'ServicePrincipal', roleDefinitionId: contributorRole }
}
resource deployEnv 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(env.id, deployPrincipalId, contributorRole)
  scope: env
  properties: { principalId: deployPrincipalId, principalType: 'ServicePrincipal', roleDefinitionId: contributorRole }
}

module logs 'blob-reader.bicep' = {
  name: '${appName}-log-access'
  scope: resourceGroup(storageResourceGroup)
  params: {
    accountName: storageAccountName
    principalId: app.identity.principalId
  }
}

output serviceUrl string = 'https://${app.properties.configuration.ingress.fqdn}'
output managedIdentity string = app.identity.principalId
