public with sharing class ReceivedByLoanAsset {
    private ApexPages.StandardSetController controller;
    
    public ReceivedByLoanAsset(ApexPages.StandardSetController controller) {
        this.controller = controller;
    }
    
    public PageReference updateReceivedBy() {
        List<Asset> assetsToUpdate = new List<Asset>();
        Set<Id> assetIds = new Set<Id>();
        
        // Get selected records
        for (Asset a : (List<Asset>) controller.getSelected()) {
            assetsToUpdate.add(new Asset(Id = a.Id));
            assetIds.add(a.Id);
        }
        
        
        // Query to get current field values
        assetsToUpdate = [SELECT Id, Received_By__c, Loan_Case__c 
                         FROM Asset 
                         WHERE Id IN :assetsToUpdate];
        
        
        
        // Store Asset and Loan Case mapping
        Map<Id, Id> assetCaseMap = new Map<Id, Id>();
        Set<Id> caseIds = new Set<Id>();

        for (Asset a : assetsToUpdate) {
			a.Received_By__c = UserInfo.getUserId();
			if (a.Loan_Case__c != null) {
                assetCaseMap.put(a.Id, a.Loan_Case__c);
                caseIds.add(a.Loan_Case__c);
            }

            a.Loan_Case__c = null;
        }

        // Query matching Related Assets
        List<Releted_Assets__c> relatedAssetsToUpdate = [
            SELECT Id, Asset__c, Case__c, SLA_Start_1__c
            FROM Releted_Assets__c
            WHERE Asset__c IN :assetIds
            AND Case__c IN :caseIds
        ];
        
        // Update Received Date only for matching Asset + Case combination
        for (Releted_Assets__c ra : relatedAssetsToUpdate) {
			if (assetCaseMap.get(ra.Asset__c) == ra.Case__c) {
                ra.SLA_Start_1__c = Date.today();
                ra.Status__c = 'With Tech Support';
            }
        }
		
         // Update Related Assets
        if (!relatedAssetsToUpdate.isEmpty()) {
            update relatedAssetsToUpdate;
        }
        
        // Perform the update if there are records
        if (!assetsToUpdate.isEmpty()) {
            update assetsToUpdate;
        }
        
        return controller.cancel();
    }
}