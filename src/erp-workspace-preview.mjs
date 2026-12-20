// UI-only preview catalog. These values control preview navigation only; they are NOT authorization policy.
export const ERP_PREVIEW_POSITIONS = [
 {id:"tenant_owner",label:"Tenant Owner",group:"Leadership",permissions:["*"]},
 {id:"branch_manager",label:"Branch Manager",group:"Branch Operations",permissions:["branches","reports","pos","inventory","finance","procurement","orders","production","hr","crm"]},
 {id:"assistant_branch_manager",label:"Assistant Branch Manager",group:"Branch Operations",permissions:["branches","reports","pos","inventory","orders","production"]},
 {id:"cashier",label:"Cashier",group:"POS & Checkout",permissions:["pos"]},
 {id:"senior_cashier",label:"Senior Cashier",group:"POS & Checkout",permissions:["pos","reports"]},
 {id:"kitchen_lead",label:"Kitchen Lead",group:"Kitchen & Production",permissions:["production","orders","inventory"]},
 {id:"kitchen_staff",label:"Kitchen Staff",group:"Kitchen & Production",permissions:["production","orders"]},
 {id:"production_supervisor",label:"Production Supervisor",group:"Kitchen & Production",permissions:["production","inventory","reports"]},
 {id:"warehouse_supervisor",label:"Warehouse Supervisor",group:"Inventory & Warehouse",permissions:["inventory","procurement","reports"]},
 {id:"warehouse_staff",label:"Warehouse Staff",group:"Inventory & Warehouse",permissions:["inventory"]},
 {id:"procurement_officer",label:"Procurement Officer",group:"Procurement & Supplier",permissions:["procurement","inventory"]},
 {id:"finance_controller",label:"Finance Controller",group:"Finance & Accounting",permissions:["finance","reports"]},
 {id:"finance_staff",label:"Finance Staff",group:"Finance & Accounting",permissions:["finance"]},
 {id:"hr_manager",label:"HR Manager",group:"HR & Workforce",permissions:["hr","branches","reports"]},
 {id:"hr_staff",label:"HR Staff",group:"HR & Workforce",permissions:["hr"]},
 {id:"delivery_coordinator",label:"Delivery Coordinator",group:"Delivery & Fulfillment",permissions:["orders","delivery"]},
 {id:"franchise_manager",label:"Franchise Manager",group:"Franchise & Expansion",permissions:["branches","franchise","reports"]}
];
export function getPreviewPosition(id){
 return ERP_PREVIEW_POSITIONS.find(position=>position.id===id) || ERP_PREVIEW_POSITIONS[0];
}
