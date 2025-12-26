using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.WebJobs;
using Microsoft.Azure.WebJobs.Extensions.Http;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using Newtonsoft.Json;

namespace EDIDCollector.Functions
{
    /// <summary>
    /// Azure Function webhook endpoint for receiving EDID data
    ///
    /// Setup Instructions:
    /// 1. Create Azure Function App (Consumption plan)
    /// 2. Create this function (HTTP trigger)
    /// 3. Add Blob Storage output binding
    /// 4. Configure function key for authentication
    /// 5. Use URL in config.json: https://yourapp.azurewebsites.net/api/CollectEDID?code=YOUR_FUNCTION_KEY
    /// </summary>
    public static class EDIDWebhook
    {
        [FunctionName("CollectEDID")]
        public static async Task<IActionResult> Run(
            [HttpTrigger(AuthorizationLevel.Function, "post", Route = null)] HttpRequest req,
            [Blob("edid-data/{rand-guid}.json", FileAccess.Write, Connection = "AzureWebJobsStorage")] Stream outputBlob,
            ILogger log)
        {
            log.LogInformation("EDID data collection request received");

            try
            {
                // Read request body
                string requestBody = await new StreamReader(req.Body).ReadToEndAsync();

                // Validate JSON
                dynamic data = JsonConvert.DeserializeObject(requestBody);

                if (data == null)
                {
                    log.LogWarning("Invalid JSON received");
                    return new BadRequestObjectResult("Invalid JSON data");
                }

                // Extract metadata for logging
                string computerName = data.ComputerName?.ToString() ?? "Unknown";
                int monitorCount = data.MonitorCount ?? 0;
                string timestamp = data.Timestamp?.ToString() ?? DateTime.UtcNow.ToString("o");

                log.LogInformation($"Collecting EDID data from {computerName}: {monitorCount} monitor(s)");

                // Write to blob storage
                byte[] bytes = System.Text.Encoding.UTF8.GetBytes(requestBody);
                await outputBlob.WriteAsync(bytes, 0, bytes.Length);

                // Optional: Send to additional destinations
                // await SendToCosmosDB(data);
                // await SendToLogAnalytics(data);
                // await SendToServiceNow(data);

                log.LogInformation($"EDID data stored successfully for {computerName}");

                return new OkObjectResult(new
                {
                    status = "success",
                    message = $"Received data from {computerName}",
                    timestamp = DateTime.UtcNow
                });
            }
            catch (JsonException ex)
            {
                log.LogError($"JSON parsing error: {ex.Message}");
                return new BadRequestObjectResult("Invalid JSON format");
            }
            catch (Exception ex)
            {
                log.LogError($"Error processing EDID data: {ex.Message}");
                return new StatusCodeResult(StatusCodes.Status500InternalServerError);
            }
        }

        /// <summary>
        /// Optional: Parse and validate EDID data structure
        /// </summary>
        private static bool ValidateEDIDData(dynamic data)
        {
            try
            {
                // Ensure required fields exist
                if (data.ComputerName == null || data.Timestamp == null || data.Monitors == null)
                {
                    return false;
                }

                // Validate monitor data
                foreach (var monitor in data.Monitors)
                {
                    if (monitor.Manufacturer == null)
                    {
                        return false;
                    }
                }

                return true;
            }
            catch
            {
                return false;
            }
        }

        /// <summary>
        /// Optional: Send data to Cosmos DB for querying
        /// </summary>
        private static async Task SendToCosmosDB(dynamic data)
        {
            // Add Cosmos DB output binding or SDK code here
            // Example:
            // await cosmosClient.GetContainer("edid", "monitors").CreateItemAsync(data);
        }

        /// <summary>
        /// Optional: Send data to Log Analytics for analysis
        /// </summary>
        private static async Task SendToLogAnalytics(dynamic data)
        {
            // Add Log Analytics ingestion code here
            // Use Data Collector API
        }

        /// <summary>
        /// Optional: Create/update CMDB record in ServiceNow
        /// </summary>
        private static async Task SendToServiceNow(dynamic data)
        {
            // Add ServiceNow REST API integration here
        }
    }
}
